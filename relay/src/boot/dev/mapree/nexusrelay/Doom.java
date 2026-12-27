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
 * Partidas de Doom: um processo Java por computador (nexus-doom.jar, GPL, a parte do relay).
 * Pedidos do computador (handle), presos a quem abriu:
 * <pre>
 * /doom/open          a chave da partida
 * /doom/f?k=CHAVE&amp;... quadro (ver DoomHost)
 * /doom/k?k=CHAVE&amp;... teclas
 * /doom/close?k=CHAVE
 * </pre>
 */
public final class Doom implements AutoCloseable {
    private static final Pattern TARGET = Pattern.compile("/doom/(f|k|close)\\?k=([0-9a-f]{32})((?:&[a-z]=[0-9a-z,]*){0,4})");
    private static final int MAX_PENDING = 8, SAVERS = 128;
    private static final String CLOSED = "o jogo fechou";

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

    /** pedido do mod: o id e o do computador no servidor, e os jogos salvos ficam guardados */
    public CompletableFuture<Reply> handle(long computer, String target) {
        return handle(computer, target, true);
    }

    private synchronized CompletableFuture<Reply> handle(long computer, String target, boolean known) {
        if (target.equals("/doom/open")) return open(computer, known);
        var m = TARGET.matcher(target);
        if (!m.matches()) return done(target.matches("(?s)/doom/(f|k|close)\\b.*") ? 400 : 404, "pedido inv\u00e1lido");
        var g = games.get(m.group(2));
        if (g == null || g.computer != computer) return done(404, CLOSED);
        g.seen = System.currentTimeMillis();
        if (m.group(1).equals("close")) {
            close(g, "o programa saiu");
            return done(200, "ok");
        }
        if (g.open && !g.child.running()) {
            close(g, "o processo saiu");
            return done(410, CLOSED);
        }
        if (g.pending >= MAX_PENDING) return done(429, "pedidos demais");
        g.pending++;
        return g.child.request("/" + m.group(1) + "?" + m.group(3).replaceFirst("^&", "")).thenApply(r -> {
            synchronized (this) {
                g.pending--;
                g.seen = System.currentTimeMillis();
                if (r.status() == 410 || r.status() == 502) close(g, "o jogo saiu");
            }
            return r;
        });
    }

    // a pasta dos jogos salvos deste computador; null: nesta partida eles nao ficam
    private String saves(long computer) {
        var wad = Path.of(config.wad()).getFileName().toString().replaceFirst("\\.[^.]*$", "");
        var all = saves.resolve(wad);
        var mine = all.resolve(Long.toString(computer));
        if (Files.isDirectory(mine)) return mine.toAbsolutePath().toString();
        try {
            Files.createDirectories(all);
            try (var kept = Files.list(all)) {
                if (kept.count() >= SAVERS) throw new IOException("j\u00e1 h\u00e1 " + SAVERS + " computadores com jogo salvo em " + all);
            }
            return Files.createDirectory(mine).toAbsolutePath().toString();
        } catch (IOException e) {
            log.accept("nexus-relay: computador " + computer + " sem jogo salvo: " + e.getMessage());
            return null;
        }
    }

    private CompletableFuture<Reply> open(long computer, boolean known) {
        var problem = problem();
        if (problem != null) return done(config.enabled() ? 502 : 403, problem);
        closeComputer(computer);
        if (games.size() >= config.sessions()) return done(429, "o Doom j\u00e1 est\u00e1 em uso (limite de " + config.sessions() + " partidas)");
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
        log.accept("nexus-relay: computador " + computer + " abriu o Doom");
        g.pending++;
        return g.child.request("/ok").thenApply(r -> {
            synchronized (this) {
                g.pending--;
                g.seen = System.currentTimeMillis();
                if (r.status() == 200 && games.containsKey(g.key)) {
                    g.open = true;
                    return Reply.text(200, g.key);
                }
                close(g, "n\u00e3o abriu");
                return Reply.text(502, "o Doom n\u00e3o abriu; veja o log do servidor");
            }
        });
    }

    /** o que falta, numa linha; null: pode abrir */
    private String problem() {
        if (!config.enabled()) return "Doom desligado no servidor (doom.enabled em config/nexus-relay.properties)";
        if (config.jar().isEmpty() || !Files.isRegularFile(Path.of(config.jar()))) {
            return "falta o nexus-doom.jar: aponte doom.jar em config/nexus-relay.properties";
        }
        if (config.wad().isEmpty() || !Files.isRegularFile(Path.of(config.wad()))) {
            return "falta o WAD: aponte doom.wad (ex.: freedoom1.wad) em config/nexus-relay.properties";
        }
        return null;
    }

    /** o computador foi desligado */
    public synchronized void closeComputer(long computer) {
        for (var g : List.copyOf(games.values())) if (g.computer == computer) close(g, "computador desligado");
    }

    private synchronized void close(Game g, String why) {
        if (!games.remove(g.key, g)) return;
        log.accept("nexus-relay: computador " + g.computer + " fechou o Doom (" + why + ")");
        workers.execute(g.child::close); // fechar espera o processo sair
    }

    private synchronized void reap() {
        long limit = System.currentTimeMillis() - idleMillis;
        for (var g : List.copyOf(games.values())) {
            if (g.open && g.seen < limit) close(g, "o computador parou de pedir");
        }
    }

    synchronized List<Child> processes() {
        return games.values().stream().map(g -> g.child).toList();
    }

    @Override
    public void close() {
        synchronized (this) {
            for (var g : List.copyOf(games.values())) close(g, "relay encerrado");
        }
        timer.shutdownNow();
        workers.close(); // o processo do jogo nao sai antes dos filhos
    }

    /** o lado do computador por HTTP, na porta do relay (sem o mod); o id e o que ele declara */
    public void control(HttpExchange x) throws IOException {
        var u = x.getRequestURI();
        var query = String.valueOf(u.getRawQuery());
        var id = Pattern.compile("(?:^|&)id=(\\d{1,9})(?:&|$)").matcher(query);
        // id e n sao do transporte (tunnel.lua); o resto e o pedido
        var rest = query.equals("null") ? "" : String.join("&", Arrays.stream(query.split("&"))
                .filter(p -> !p.startsWith("id=") && !p.startsWith("n=")).toList());
        var answer = id.find() ? handle(Long.parseLong(id.group(1)), u.getRawPath() + (rest.isEmpty() ? "" : "?" + rest), false)
                : done(400, "falta o id");
        // responde depois, sem prender uma thread do relay enquanto espera
        answer.thenAcceptAsync(r -> {
            try (x) {
                x.getResponseHeaders().set("Content-Type", "application/octet-stream");
                x.sendResponseHeaders(r.status(), r.body().length == 0 ? -1 : r.body().length);
                x.getResponseBody().write(r.body());
            } catch (IOException ignored) {
                // o computador desistiu
            }
        }, workers);
    }

    private static CompletableFuture<Reply> done(int status, String message) {
        return CompletableFuture.completedFuture(new Reply(status, message.getBytes(StandardCharsets.UTF_8), "text/plain; charset=utf-8"));
    }
}
