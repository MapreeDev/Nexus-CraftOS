package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpExchange;

import java.io.IOException;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.security.MessageDigest;
import java.security.SecureRandom;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Consumer;
import java.util.regex.Pattern;

/**
 * The video card (WebGPU). One session per computer, each in a process (nexus-gpu.jar), here or in a
 * relay on the card's machine (gpu.url). Requests from the computer (handle), tied to whoever opened them:
 * <pre>
 * /gpu/open               "key card name"
 * /gpu/b?k=KEY&amp;...      body: commands; reply: errors, reads and the frame (see GpuHost)
 * /gpu/close?k=KEY
 * </pre>
 */
public final class Gpu implements AutoCloseable {
    static final int MAX_BODY = 8 << 20;
    private static final Pattern TARGET = Pattern.compile("/gpu/(b|close)\\?k=([0-9a-f]{32})((?:&[a-z]=[0-9a-zx,]*){0,6})");
    private static final int MAX_PENDING = 3, OPEN_TIMEOUT = 20_000;
    /** internal network: past this, the card machine is down, and the page needs to know soon */
    private static final int CONNECT_TIMEOUT = 700;
    private static final String CLOSED = Msg.of("gpu_session_closed", "the card session closed");

    private static final class Session {
        long computer, seen;
        int pending;
        boolean open;
        String key;
        Child child;
    }

    private final GpuConfig config;
    private final Consumer<String> log;
    private final long idleMillis;
    private final Map<String, Session> sessions = new LinkedHashMap<>();
    private final SecureRandom random = new SecureRandom();
    private final Set<Long> remote = ConcurrentHashMap.newKeySet(); // who opened a session on the other relay
    private final ExecutorService workers = Executors.newVirtualThreadPerTaskExecutor();
    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor(
            Thread.ofPlatform().daemon().name("nexus-relay-gpu").factory());

    public Gpu(GpuConfig config, Consumer<String> log) {
        this(config, log, 30_000);
    }

    Gpu(GpuConfig config, Consumer<String> log, long idleMillis) {
        this.config = config;
        this.log = log;
        this.idleMillis = idleMillis;
        long every = Math.max(100, idleMillis / 4);
        timer.scheduleWithFixedDelay(this::reap, every, every, TimeUnit.MILLISECONDS);
    }

    public CompletableFuture<Reply> handle(long computer, String target, byte[] body) {
        if (body.length > MAX_BODY) return done(413, Msg.of("request_too_big", "request too big"));
        if (config.url().isEmpty()) return local(computer, target, body);
        if (target.equals("/gpu/open")) remote.add(computer);
        return forward(computer, target, body);
    }

    private synchronized CompletableFuture<Reply> local(long computer, String target, byte[] body) {
        if (target.equals("/gpu/open")) return open(computer);
        if (target.equals("/gpu/drop")) {
            closeLocal(computer);
            return done(200, "ok");
        }
        var m = TARGET.matcher(target);
        if (!m.matches()) return done(target.matches("(?s)/gpu/(b|close)\\b.*") ? 400 : 404, Msg.of("invalid_request", "invalid request"));
        var s = sessions.get(m.group(2));
        if (s == null || s.computer != computer) return done(404, CLOSED);
        s.seen = System.currentTimeMillis();
        if (m.group(1).equals("close")) {
            close(s, "the program left");
            return done(200, "ok");
        }
        if (s.open && !s.child.running()) {
            close(s, "the process left");
            return done(410, CLOSED);
        }
        if (s.pending >= MAX_PENDING) return done(429, Msg.of("too_many_requests", "too many requests"));
        return ask(s, "/b?" + m.group(3).replaceFirst("^&", ""), body, config.timeout()).thenApply(r -> {
            synchronized (this) {
                if (r.status() == 410 || r.status() == 502) close(s, "the card stopped");
            }
            return r;
        });
    }

    /** a request to the process, with a time limit: if it runs over, the process dies */
    private CompletableFuture<Reply> ask(Session s, String path, byte[] body, int millis) {
        s.pending++;
        var child = s.child;
        // the caller is a computer's thread: neither starting the process nor writing to it may block it
        return CompletableFuture.supplyAsync(() -> child.request(path, body), workers).thenCompose(f -> f).orTimeout(millis, TimeUnit.MILLISECONDS).exceptionally(e -> {
            child.kill();
            synchronized (this) {
                close(s, "stalled");
            }
            return Reply.text(410, Msg.of("gpu_timeout", "the card took too long: session closed"));
        }).thenApply(r -> {
            synchronized (this) {
                s.pending--;
                s.seen = System.currentTimeMillis();
            }
            return r;
        });
    }

    private CompletableFuture<Reply> open(long computer) {
        if (!config.enabled()) return done(403, Msg.of("gpu_disabled", "WebGPU is off on the server (gpu.enabled in config/nexus-relay.properties)"));
        if (config.jar().isEmpty() || !Files.isRegularFile(Path.of(config.jar()))) {
            return done(502, Msg.of("gpu_jar_missing", "nexus-gpu.jar is missing: set gpu.jar in config/nexus-relay.properties"));
        }
        closeLocal(computer);
        if (sessions.size() >= config.sessions()) return done(429, Msg.of("gpu_busy", "the card is already in use (limit of {n} sessions)", "n", config.sessions()));
        var s = new Session();
        s.computer = computer;
        s.seen = System.currentTimeMillis();
        var bytes = new byte[16];
        random.nextBytes(bytes);
        s.key = HexFormat.of().formatHex(bytes);
        s.child = new Child(List.of(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx" + config.heap() + "m", "-Xss512k", "-XX:+UseSerialGC", "-XX:TieredStopAtLevel=1",
                "-XX:ReservedCodeCacheSize=32m", "-Djava.awt.headless=true",
                "--enable-native-access=ALL-UNNAMED", "-jar", config.jar(), "" + config.memory()), Long.MAX_VALUE / 2, Msg.of("card_process", "card process"));
        sessions.put(s.key, s);
        log.accept("nexus-relay: computer " + computer + " opened the card");
        return ask(s, "/ok", new byte[0], OPEN_TIMEOUT).thenApply(r -> {
            synchronized (this) {
                if (r.status() == 200 && sessions.containsKey(s.key)) {
                    s.open = true;
                    return Reply.text(200, s.key + " " + new String(r.body(), StandardCharsets.UTF_8));
                }
                close(s, "did not open");
                var why = new String(r.body(), StandardCharsets.UTF_8);
                return Reply.text(502, Msg.of("gpu_open_failed", "the card did not open: {why}", "why", why));
            }
        });
    }

    /** gpu.url: the same request to the card's relay, with the secret and the computer's id */
    private CompletableFuture<Reply> forward(long computer, String target, byte[] body) {
        var url = config.url() + target + (target.contains("?") ? "&" : "?") + "id=" + computer;
        return CompletableFuture.supplyAsync(() -> {
            try {
                var c = (HttpURLConnection) URI.create(url).toURL().openConnection();
                c.setConnectTimeout(CONNECT_TIMEOUT);
                c.setReadTimeout(Math.max(config.timeout(), OPEN_TIMEOUT) + 5_000);
                c.setInstanceFollowRedirects(false);
                if (!config.token().isEmpty()) c.setRequestProperty("Authorization", "Bearer " + config.token());
                c.setRequestMethod("POST");
                c.setDoOutput(true);
                c.setFixedLengthStreamingMode(body.length);
                try (var out = c.getOutputStream()) {
                    out.write(body);
                }
                int status = c.getResponseCode();
                try (InputStream in = status < 400 ? c.getInputStream() : c.getErrorStream()) {
                    return new Reply(status, in == null ? new byte[0] : in.readNBytes(16 << 20), "application/octet-stream");
                }
            } catch (IOException | IllegalArgumentException e) {
                // no address in the message: it goes on to the computer
                log.accept("nexus-relay: the card machine did not answer: " + e.getClass().getSimpleName());
                return Reply.text(502, Msg.of("gpu_host_no_reply", "the card machine did not answer"));
            }
        }, workers);
    }

    /** the computer was turned off */
    public void closeComputer(long computer) {
        if (config.url().isEmpty()) closeLocal(computer);
        else if (remote.remove(computer)) forward(computer, "/gpu/drop", new byte[0]);
    }

    private synchronized void closeLocal(long computer) {
        for (var s : List.copyOf(sessions.values())) if (s.computer == computer) close(s, "computer turned off or new session");
    }

    private synchronized void close(Session s, String why) {
        if (!sessions.remove(s.key, s)) return;
        log.accept("nexus-relay: computer " + s.computer + " closed the card (" + why + ")");
        workers.execute(s.child::close); // closing waits for the process to exit
    }

    private synchronized void reap() {
        long limit = System.currentTimeMillis() - idleMillis;
        for (var s : List.copyOf(sessions.values())) {
            if (s.open && s.pending == 0 && s.seen < limit) close(s, "the computer stopped asking");
        }
    }

    synchronized List<Child> processes() {
        return sessions.values().stream().map(s -> s.child).toList();
    }

    @Override
    public void close() {
        synchronized (this) {
            for (var s : List.copyOf(sessions.values())) close(s, "relay stopped");
        }
        timer.shutdownNow();
        workers.close(); // the card process does not exit before its children
    }

    /**
     * The request over HTTP, on the relay port. With gpu.token, only whoever has it (the mod of another server); without it, only
     * this machine. The id is what the request declares.
     */
    public void control(HttpExchange x) throws IOException {
        var given = String.valueOf(x.getRequestHeaders().getFirst("Authorization"));
        boolean allowed = config.token().isEmpty() ? x.getRemoteAddress().getAddress().isLoopbackAddress()
                : MessageDigest.isEqual(given.getBytes(StandardCharsets.UTF_8), ("Bearer " + config.token()).getBytes(StandardCharsets.UTF_8));
        var u = x.getRequestURI();
        var query = String.valueOf(u.getRawQuery());
        var id = Pattern.compile("(?:^|&)id=(\\d{1,9})(?:&|$)").matcher(query);
        // id and n belong to the transport; the rest is the request
        var rest = query.equals("null") ? "" : String.join("&", Arrays.stream(query.split("&"))
                .filter(p -> !p.startsWith("id=") && !p.startsWith("n=")).toList());
        CompletableFuture<Reply> answer;
        if (!allowed) answer = done(403, Msg.of("gpu_forbidden", "no permission"));
        else if (!id.find()) answer = done(400, Msg.of("missing_id", "missing id"));
        else answer = handle(Long.parseLong(id.group(1)), u.getRawPath() + (rest.isEmpty() ? "" : "?" + rest),
                x.getRequestBody().readNBytes(MAX_BODY + 1));
        // reply later, without holding a thread while the card works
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
