package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpExchange;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.SecureRandom;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Consumer;
import java.util.regex.Pattern;

/**
 * Doom games: one Java process per computer (nexus-doom.jar, GPL, the relay part).
 * Requests from the computer (handle), tied to whoever opened them:
 * <pre>
 * /doom/open          the game key
 * /doom/f?k=KEY&amp;... frame (see DoomHost)
 * /doom/k?k=KEY&amp;... keys
 * /doom/close?k=KEY
 * </pre>
 */
public final class Doom implements AutoCloseable {
    private static final Pattern TARGET = Pattern.compile("/doom/(f|k|close)\\?k=([0-9a-f]{32})((?:&[a-z]=[0-9a-z,]*){0,4})");
    private static final int MAX_PENDING = 8, SAVERS = 128;
    private static final String CLOSED = Msg.of("doom_game_closed", "the game closed");

    private static final class Game {
        long computer, seen;
        int pending;
        boolean open;
        String key;
        Child child;
    }

    private final Path saves;
    private final DoomConfig config;
    private final Consumer<String> log;
    private final long idleMillis;
    private final Map<String, Game> games = new LinkedHashMap<>();
    private final SecureRandom random = new SecureRandom();
    private final ExecutorService workers = Executors.newVirtualThreadPerTaskExecutor();
    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor(
            Thread.ofPlatform().daemon().name("nexus-relay-doom").factory());

    public Doom(DoomConfig config, Consumer<String> log) {
        this(config, log, 15_000);
    }

    Doom(DoomConfig config, Consumer<String> log, long idleMillis) {
        this(config, log, idleMillis, Path.of("nexus-relay-doom-saves"));
    }

    Doom(DoomConfig config, Consumer<String> log, long idleMillis, Path saves) {
        this.saves = saves;
        this.config = config;
        this.log = log;
        this.idleMillis = idleMillis;
        long every = Math.max(100, idleMillis / 4);
        timer.scheduleWithFixedDelay(this::reap, every, every, TimeUnit.MILLISECONDS);
    }

    /** Request from the mod: the id is the computer's id on the server, and saved games are kept */
    public CompletableFuture<Reply> handle(long computer, String target) {
        return handle(computer, target, true);
    }

    private synchronized CompletableFuture<Reply> handle(long computer, String target, boolean known) {
        if (target.equals("/doom/open")) return open(computer, known);
        var m = TARGET.matcher(target);
        if (!m.matches()) return done(target.matches("(?s)/doom/(f|k|close)\\b.*") ? 400 : 404, Msg.of("invalid_request", "invalid request"));
        var g = games.get(m.group(2));
        if (g == null || g.computer != computer) return done(404, CLOSED);
        g.seen = System.currentTimeMillis();
        if (m.group(1).equals("close")) {
            close(g, "the program left");
            return done(200, "ok");
        }
        if (g.open && !g.child.running()) {
            close(g, "the process left");
            return done(410, CLOSED);
        }
        if (g.pending >= MAX_PENDING) return done(429, Msg.of("too_many_requests", "too many requests"));
        g.pending++;
        return g.child.request("/" + m.group(1) + "?" + m.group(3).replaceFirst("^&", "")).thenApply(r -> {
            synchronized (this) {
                g.pending--;
                g.seen = System.currentTimeMillis();
                if (r.status() == 410 || r.status() == 502) close(g, "the game left");
            }
            return r;
        });
    }

    // this computer's saved-games folder; null: in this game they are not kept
    private String saves(long computer) {
        var wad = Path.of(config.wad()).getFileName().toString().replaceFirst("\\.[^.]*$", "");
        var all = saves.resolve(wad);
        var mine = all.resolve(Long.toString(computer));
        if (Files.isDirectory(mine)) return mine.toAbsolutePath().toString();
        try {
            Files.createDirectories(all);
            try (var kept = Files.list(all)) {
                if (kept.count() >= SAVERS) throw new IOException("already " + SAVERS + " computers with a saved game in " + all);
            }
            return Files.createDirectory(mine).toAbsolutePath().toString();
        } catch (IOException e) {
            log.accept("nexus-relay: computer " + computer + " has no saved game: " + e.getMessage());
            return null;
        }
    }

    private CompletableFuture<Reply> open(long computer, boolean known) {
        var problem = problem();
        if (problem != null) return done(config.enabled() ? 502 : 403, problem);
        closeComputer(computer);
        if (games.size() >= config.sessions()) return done(429, Msg.of("doom_busy", "Doom is already in use (limit of {n} games)", "n", config.sessions()));
        var g = new Game();
        g.computer = computer;
        g.seen = System.currentTimeMillis();
        var bytes = new byte[16];
        random.nextBytes(bytes);
        g.key = HexFormat.of().formatHex(bytes);
        var command = new ArrayList<>(List.of(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx" + config.memory() + "m", "-Xss1m", "-XX:+UseSerialGC"));
        var store = known ? saves(computer) : null;
        if (store != null) command.add("-Dnexusdoom.saves=" + store);
        command.addAll(List.of("-jar", config.jar(), config.wad()));
        g.child = new Child(command, Long.MAX_VALUE / 2, "Doom");
        games.put(g.key, g);
        log.accept("nexus-relay: computer " + computer + " opened Doom");
        g.pending++;
        return g.child.request("/ok").thenApply(r -> {
            synchronized (this) {
                g.pending--;
                g.seen = System.currentTimeMillis();
                if (r.status() == 200 && games.containsKey(g.key)) {
                    g.open = true;
                    return Reply.text(200, g.key);
                }
                close(g, "did not open");
                return Reply.text(502, Msg.of("doom_open_failed", "Doom did not open; see the server log"));
            }
        });
    }

    /** what is missing, in one line; null: it can open */
    private String problem() {
        if (!config.enabled()) return Msg.of("doom_disabled", "Doom is off on the server (doom.enabled in config/nexus-relay.properties)");
        if (config.jar().isEmpty() || !Files.isRegularFile(Path.of(config.jar()))) {
            return Msg.of("doom_jar_missing", "nexus-doom.jar is missing: set doom.jar in config/nexus-relay.properties");
        }
        if (config.wad().isEmpty() || !Files.isRegularFile(Path.of(config.wad()))) {
            return Msg.of("doom_wad_missing", "the WAD is missing: set doom.wad (e.g. freedoom1.wad) in config/nexus-relay.properties");
        }
        return null;
    }

    /** the computer was turned off */
    public synchronized void closeComputer(long computer) {
        for (var g : List.copyOf(games.values())) if (g.computer == computer) close(g, "computer turned off");
    }

    private synchronized void close(Game g, String why) {
        if (!games.remove(g.key, g)) return;
        log.accept("nexus-relay: computer " + g.computer + " closed Doom (" + why + ")");
        workers.execute(g.child::close); // closing waits for the process to exit
    }

    private synchronized void reap() {
        long limit = System.currentTimeMillis() - idleMillis;
        for (var g : List.copyOf(games.values())) {
            if (g.open && g.seen < limit) close(g, "the computer stopped asking");
        }
    }

    synchronized List<Child> processes() {
        return games.values().stream().map(g -> g.child).toList();
    }

    @Override
    public void close() {
        synchronized (this) {
            for (var g : List.copyOf(games.values())) close(g, "relay stopped");
        }
        timer.shutdownNow();
        workers.close(); // the game process does not exit before its children
    }

    /** The computer's side over HTTP, on the relay port (without the mod); the id is what it declares */
    public void control(HttpExchange x) throws IOException {
        var u = x.getRequestURI();
        var query = String.valueOf(u.getRawQuery());
        var id = Pattern.compile("(?:^|&)id=(\\d{1,9})(?:&|$)").matcher(query);
        // id and n belong to the transport (tunnel.lua), not the request; the rest is the request
        var rest = query.equals("null") ? "" : String.join("&", Arrays.stream(query.split("&"))
                .filter(p -> !p.startsWith("id=") && !p.startsWith("n=")).toList());
        var answer = id.find() ? handle(Long.parseLong(id.group(1)), u.getRawPath() + (rest.isEmpty() ? "" : "?" + rest), false)
                : done(400, Msg.of("missing_id", "missing id"));
        // reply later, without holding a relay thread while waiting
        answer.thenAcceptAsync(r -> {
            try (x) {
                x.getResponseHeaders().set("Content-Type", "application/octet-stream");
                x.sendResponseHeaders(r.status(), r.body().length == 0 ? -1 : r.body().length);
                x.getResponseBody().write(r.body());
            } catch (IOException ignored) {
                // the computer gave up
            }
        }, workers);
    }

    private static CompletableFuture<Reply> done(int status, String message) {
        return CompletableFuture.completedFuture(new Reply(status, message.getBytes(StandardCharsets.UTF_8), "text/plain; charset=utf-8"));
    }
}
