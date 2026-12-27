package dev.mapree.nexusrelay;

import com.sun.net.httpserver.Headers;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Consumer;
import java.util.regex.Pattern;

/**
 * HTTP servers of computers published outside the game. The computer opens a
 * tunnel, asks for the next request and answers; a request from outside only enters the queue
 * of the computer that opened that address. Requests from the computer (handle):
 * <pre>
 * /tunnel/open?p=PORT       "key address"
 * /tunnel/next?k=KEY       200 "n\nMETHOD\npath\nname: value\n...\n\nbody", 204 nothing, 410 closed
 * /tunnel/reply?k=&amp;r=&amp;s=    body: "name: value\n...\n\nbody"
 * /tunnel/close?k=KEY
 * </pre>
 */
public final class Tunnels implements AutoCloseable {
    private static final int MAX_PENDING = 16, MAX_HEADERS = 100, MAX_HEADER_BYTES = 16 * 1024, OPEN_SECONDS = 30;
    private static final Pattern HEADER = Pattern.compile("([!#$%&'*+.^_`|~0-9A-Za-z-]+): ([^\\x00-\\x08\\x0A-\\x1F\\x7F]*)");
    private static final Set<String> HOP = Set.of("connection", "keep-alive", "proxy-authenticate", "proxy-authorization",
            "proxy-connection", "te", "trailer", "transfer-encoding", "upgrade", "content-length", "expect", "date");

    private static final class Pending {
        final CompletableFuture<Reply> answer = new CompletableFuture<>();
        final List<String> headers = new ArrayList<>();
        String id;
        byte[] request;
    }

    private static final class Tunnel {
        long computer, seen, filled;
        double tokens;
        String key, name, url;
        boolean closed;
        HttpServer server;
        Cloudflared cloudflared;
        CompletableFuture<Reply> poll;
        final Map<String, Pending> pending = new HashMap<>();
        final Deque<Pending> queue = new ArrayDeque<>();
    }

    private final TunnelConfig config;
    private final Consumer<String> log;
    private final long requestMillis, idleMillis, pollMillis;
    private final Map<String, Tunnel> byKey = new HashMap<>();
    private final SecureRandom random = new SecureRandom();
    private final ExecutorService workers = Executors.newVirtualThreadPerTaskExecutor();
    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor(
            Thread.ofPlatform().daemon().name("nexus-relay-tunnel").factory());
    private final List<CompletableFuture<?>> stopping = new ArrayList<>();
    private HttpServer fixed; // fixed address: one port only, chosen by the owner
    private long seq;

    public Tunnels(TunnelConfig config, Consumer<String> log) {
        this(config, log, 30_000, 40_000, 20_000);
    }

    Tunnels(TunnelConfig config, Consumer<String> log, long requestMillis, long idleMillis, long pollMillis) {
        this.config = config;
        this.log = log;
        this.requestMillis = requestMillis;
        this.idleMillis = idleMillis;
        this.pollMillis = pollMillis;
        long every = Math.max(50, idleMillis / 4);
        timer.scheduleWithFixedDelay(this::reap, every, every, TimeUnit.MILLISECONDS);
        if (config.enabled() && !config.url().isEmpty()) {
            try {
                fixed = listen(config.port(), this::route);
            } catch (IOException e) {
                log.accept("nexus-relay: tunnel port " + config.port() + " did not open: " + e.getMessage());
            }
        }
    }

    InetSocketAddress fixedAddress() {
        return fixed.getAddress();
    }

    int fixedPort() {
        return fixed.getAddress().getPort();
    }

    // ---- computer side ----

    public synchronized CompletableFuture<Reply> handle(long computer, String target, byte[] body) {
        int mark = target.indexOf('?');
        var path = mark < 0 ? target : target.substring(0, mark);
        var q = query(mark < 0 ? "" : target.substring(mark + 1));
        if (path.equals("/tunnel/open")) return open(computer, q.getOrDefault("p", ""));
        var t = byKey.get(q.getOrDefault("k", ""));
        if (t == null || t.computer != computer) return done(404, Msg.of("tunnel_closed", "tunnel closed"));
        t.seen = System.currentTimeMillis();
        switch (path) {
            case "/tunnel/next": return next(t);
            case "/tunnel/reply": return reply(t, q.getOrDefault("r", ""), q.getOrDefault("s", ""), body);
            case "/tunnel/close":
                close(t, "close");
                return done(200, "ok");
            default: return done(404, Msg.of("nothing_here", "nothing here"));
        }
    }

    private CompletableFuture<Reply> open(long computer, String port) {
        if (!config.enabled()) return done(403, Msg.of("tunnel_disabled", "tunnel is off on the server (tunnel.enabled)"));
        if (!port.matches("[1-9]\\d{0,4}")) return done(400, Msg.of("invalid_port", "invalid port"));
        if (byKey.values().stream().filter(t -> t.computer == computer).count() >= config.perComputer()) {
            return done(429, Msg.of("tunnel_limit_computer", "tunnel limit for this computer"));
        }
        if (byKey.size() >= config.total()) return done(429, Msg.of("tunnel_limit_server", "tunnel limit on the server"));
        var t = new Tunnel();
        t.computer = computer;
        t.key = hex(16);
        t.name = hex(6);
        t.tokens = config.rps();
        t.filled = System.nanoTime();
        var opened = new CompletableFuture<Reply>();
        if (!config.url().isEmpty()) {
            if (fixed == null) return done(502, Msg.of("tunnel_port_not_open", "the tunnel port did not open on the server"));
            var base = config.url().replaceAll("/+$", "");
            byKey.put(t.key, t);
            opened(t, base.contains("*") ? base.replace("*", t.name) : base + "/" + t.name, port, opened);
            return opened;
        }
        try {
            t.server = listen(0, x -> serve(x, t, target(x)));
            t.cloudflared = new Cloudflared(config.cloudflared(), t.server.getAddress().getPort(), () -> close(t, "cloudflared left"));
        } catch (IOException e) {
            if (t.server != null) t.server.stop(0);
            return done(502, e.getMessage());
        }
        byKey.put(t.key, t);
        t.cloudflared.url.orTimeout(OPEN_SECONDS, TimeUnit.SECONDS).whenCompleteAsync((url, error) -> {
            synchronized (this) {
                if (error != null) { // the process may also have exited and closed the tunnel already
                    log.accept("nexus-relay: cloudflared " + error.getMessage());
                    close(t, "no address");
                    opened.complete(Reply.text(502, Msg.of("tunnel_no_url", "the cloudflared gave no address; check the internet connection")));
                } else if (t.closed) {
                    opened.complete(Reply.text(410, Msg.of("tunnel_closed", "tunnel closed")));
                } else {
                    opened(t, url, port, opened);
                }
            }
        }, workers);
        return opened;
    }

    private void opened(Tunnel t, String url, String port, CompletableFuture<Reply> answer) {
        t.url = url;
        t.seen = System.currentTimeMillis();
        log.accept("nexus-relay: computer " + t.computer + " opened tunnel " + url + " (port " + port + ")");
        answer.complete(Reply.text(200, t.key + " " + url));
    }

    private CompletableFuture<Reply> next(Tunnel t) {
        if (t.poll != null) t.poll.complete(Reply.text(204, ""));
        t.poll = null;
        var p = t.queue.poll();
        if (p != null) return CompletableFuture.completedFuture(new Reply(200, p.request, ""));
        var f = new CompletableFuture<Reply>();
        t.poll = f;
        timer.schedule(() -> {
            synchronized (this) {
                if (t.poll != f) return;
                t.poll = null;
                t.seen = System.currentTimeMillis();
                f.complete(Reply.text(204, ""));
            }
        }, pollMillis, TimeUnit.MILLISECONDS);
        return f;
    }

    private CompletableFuture<Reply> reply(Tunnel t, String id, String status, byte[] body) {
        var p = t.pending.get(id);
        if (p == null || p.id == null || p.answer.isDone()) return done(404, Msg.of("request_expired", "request already answered or expired"));
        int end = 0; // end of the headers: the first empty line
        while (end < body.length && !(body[end] == '\n' && (end == 0 || body[end - 1] == '\n'))) end++;
        boolean ok = end < body.length && end <= MAX_HEADER_BYTES && status.matches("[2-5]\\d\\d");
        if (ok) {
            for (var line : new String(body, 0, end, StandardCharsets.ISO_8859_1).split("\n")) {
                if (line.isEmpty()) continue;
                ok &= HEADER.matcher(line).matches();
                p.headers.add(line);
            }
        }
        boolean large = body.length - end - 1 > config.maxBody();
        if (!ok || large) {
            p.headers.clear();
            p.answer.complete(Reply.text(502, Msg.of("response_refused", "response refused")));
            return large ? done(413, Msg.of("response_too_big", "response too big")) : done(400, Msg.of("invalid_response", "invalid response"));
        }
        p.answer.complete(new Reply(Integer.parseInt(status), Arrays.copyOfRange(body, end + 1, body.length), ""));
        return done(200, "ok");
    }

    /** the computer was turned off */
    public synchronized void closeComputer(long computer) {
        for (var t : List.copyOf(byKey.values())) if (t.computer == computer) close(t, "computer turned off");
    }

    private synchronized void close(Tunnel t, String why) {
        if (t.closed) return;
        t.closed = true;
        byKey.remove(t.key);
        t.pending.values().forEach(p -> p.answer.complete(Reply.text(502, Msg.of("computer_off", "computer turned off"))));
        t.queue.clear();
        if (t.poll != null) t.poll.complete(Reply.text(410, Msg.of("tunnel_closed", "tunnel closed")));
        if (t.cloudflared != null) stopping.add(t.cloudflared.stop());
        // stop accepting now and wait up to 1 s for the replies in progress
        if (t.server != null) workers.execute(() -> t.server.stop(1));
        if (t.url != null) log.accept("nexus-relay: computer " + t.computer + " closed tunnel " + t.url + " (" + why + ")");
    }

    private synchronized void reap() {
        long limit = System.currentTimeMillis() - idleMillis;
        for (var t : List.copyOf(byKey.values())) {
            if (t.url != null && t.poll == null && t.seen < limit) close(t, "the computer stopped answering");
        }
    }

    @Override
    public synchronized void close() {
        for (var t : List.copyOf(byKey.values())) close(t, "relay stopped");
        if (fixed != null) fixed.stop(0);
        timer.shutdownNow();
        stopping.forEach(CompletableFuture::join); // the game process does not exit before them
        stopping.clear();
    }

    /** The computer's side over HTTP, on the relay port (without the mod); the id is what it declares. Public: Relay comes from another class loader */
    public void control(HttpExchange x) throws IOException {
        var target = target(x);
        var id = query(String.valueOf(x.getRequestURI().getRawQuery())).getOrDefault("id", "");
        var body = x.getRequestBody().readNBytes(config.maxBody() + MAX_HEADER_BYTES + 2);
        var answer = id.matches("\\d{1,9}") ? handle(Long.parseLong(id), target, body) : done(400, Msg.of("missing_id", "missing id"));
        // reply later, without holding a relay thread while waiting
        answer.thenAcceptAsync(r -> {
            try (x) {
                x.getResponseHeaders().set("Content-Type", "application/octet-stream");
                send(x, r.status(), r.body());
            } catch (IOException ignored) {
                // the computer gave up
            }
        }, workers);
    }

    // ---- outside ----

    private HttpServer listen(int port, com.sun.net.httpserver.HttpHandler handler) throws IOException {
        var server = HttpServer.create(new InetSocketAddress(InetAddress.getByName("127.0.0.1"), port), 0);
        server.createContext("/", handler);
        server.setExecutor(workers);
        // the HttpServer thread inherits the "daemon" flag of whoever starts it, and a virtual one always is
        try {
            Thread.ofVirtual().start(server::start).join();
        } catch (InterruptedException e) {
            throw new IOException(e);
        }
        return server;
    }

    /** fixed address: finds the computer by the subdomain or by the first segment of the path */
    private void route(HttpExchange x) throws IOException {
        var base = config.url().replaceAll("/+$", "");
        var target = target(x);
        String name = "", rest = target;
        if (base.contains("*")) {
            var host = String.valueOf(x.getRequestHeaders().getFirst("Host")).toLowerCase(Locale.ROOT).replaceAll(":\\d*$", "");
            var suffix = base.substring(base.indexOf('*') + 1).toLowerCase(Locale.ROOT);
            if (host.endsWith(suffix)) name = host.substring(0, host.length() - suffix.length());
        } else {
            var prefix = URI.create(base).getRawPath() + "/";
            if (target.startsWith(prefix)) {
                int end = prefix.length();
                while (end < target.length() && target.charAt(end) != '/' && target.charAt(end) != '?') end++;
                name = target.substring(prefix.length(), end);
                rest = target.substring(end);
                if (!rest.startsWith("/")) rest = "/" + rest;
            }
        }
        Tunnel found = null;
        synchronized (this) {
            for (var t : byKey.values()) if (t.name.equals(name)) found = t;
        }
        serve(x, found, rest);
    }

    private void serve(HttpExchange x, Tunnel t, String target) throws IOException {
        try (x) {
            var headers = x.getRequestHeaders();
            int count = 0, size = 0;
            for (var h : headers.entrySet()) {
                for (var v : h.getValue()) {
                    count++;
                    size += h.getKey().length() + v.length() + 4;
                }
            }
            if (count > MAX_HEADERS || size > MAX_HEADER_BYTES) {
                fail(x, 431, Msg.of("too_many_headers", "too many headers"));
                return;
            }
            var p = new Pending();
            var id = reserve(t, p);
            if (id == null) {
                if (t == null || t.closed) fail(x, 502, Msg.of("computer_off", "computer turned off"));
                else fail(x, 429, Msg.of("too_many_requests", "too many requests"));
                return;
            }
            try {
                var body = x.getRequestBody().readNBytes(config.maxBody() + 1);
                if (body.length > config.maxBody()) {
                    fail(x, 413, Msg.of("body_too_big", "body too big"));
                    return;
                }
                deliver(t, p, id, encode(id, x.getRequestMethod(), target, headers, body));
                var r = p.answer.get(requestMillis, TimeUnit.MILLISECONDS);
                for (var line : p.headers) {
                    int colon = line.indexOf(": ");
                    var name = line.substring(0, colon);
                    if (!HOP.contains(name.toLowerCase(Locale.ROOT))) x.getResponseHeaders().add(name, line.substring(colon + 2));
                }
                send(x, r.status(), r.body());
            } catch (TimeoutException e) {
                fail(x, 504, Msg.of("computer_no_reply", "the computer did not reply"));
            } catch (InterruptedException | ExecutionException e) {
                fail(x, 502, Msg.of("computer_no_reply", "the computer did not reply"));
            } finally {
                synchronized (this) {
                    t.pending.remove(id);
                    t.queue.remove(p);
                }
            }
        }
    }

    /** the request's slot, reserved before reading the body; null: tunnel closed or too many requests */
    private synchronized String reserve(Tunnel t, Pending p) {
        if (t == null || t.closed) return null;
        long now = System.nanoTime();
        t.tokens = Math.min(config.rps(), t.tokens + (now - t.filled) / 1e9 * config.rps());
        t.filled = now;
        if (t.tokens < 1 || t.pending.size() >= MAX_PENDING) return null;
        t.tokens--;
        var id = Long.toString(++seq);
        t.pending.put(id, p);
        return id;
    }

    private synchronized void deliver(Tunnel t, Pending p, String id, byte[] request) {
        p.id = id;
        p.request = request;
        if (t.closed) return; // already completed with 502
        if (t.poll != null) {
            var poll = t.poll;
            t.poll = null;
            t.seen = System.currentTimeMillis();
            poll.complete(new Reply(200, request, ""));
        } else {
            t.queue.add(p);
        }
    }

    private static byte[] encode(String id, String method, String target, Headers headers, byte[] body) {
        Set<String> drop = new HashSet<>(HOP);
        drop.remove("date");
        for (var v : headers.getOrDefault("Connection", List.of())) {
            for (var name : v.split(",")) drop.add(name.strip().toLowerCase(Locale.ROOT));
        }
        var head = new StringBuilder(id).append('\n').append(line(method)).append('\n').append(line(target)).append('\n');
        headers.forEach((key, values) -> {
            var name = key.toLowerCase(Locale.ROOT);
            if (!drop.contains(name)) {
                head.append(line(name)).append(": ").append(line(String.join(name.equals("cookie") ? "; " : ", ", values))).append('\n');
            }
        });
        var out = new ByteArrayOutputStream();
        out.writeBytes(head.append('\n').toString().getBytes(StandardCharsets.ISO_8859_1));
        out.writeBytes(body);
        return out.toByteArray();
    }

    private static String line(String s) {
        return s.replace('\r', ' ').replace('\n', ' ').replace('\0', ' ');
    }

    private static String target(HttpExchange x) {
        var u = x.getRequestURI();
        return u.getRawPath() + (u.getRawQuery() == null ? "" : "?" + u.getRawQuery());
    }

    private static void fail(HttpExchange x, int status, String message) throws IOException {
        x.getResponseHeaders().set("Content-Type", "text/plain; charset=utf-8");
        send(x, status, message.getBytes(StandardCharsets.UTF_8));
    }

    private static void send(HttpExchange x, int status, byte[] body) throws IOException {
        boolean empty = body.length == 0 || status == 204 || status == 304 || x.getRequestMethod().equals("HEAD");
        x.sendResponseHeaders(status, empty ? -1 : body.length);
        if (!empty) x.getResponseBody().write(body);
    }

    private static CompletableFuture<Reply> done(int status, String message) {
        return CompletableFuture.completedFuture(Reply.text(status, message));
    }

    private String hex(int bytes) {
        var b = new byte[bytes];
        random.nextBytes(b);
        return HexFormat.of().formatHex(b);
    }

    private static Map<String, String> query(String q) {
        Map<String, String> out = new HashMap<>();
        for (var pair : q.split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0) out.putIfAbsent(pair.substring(0, eq), pair.substring(eq + 1));
        }
        return out;
    }
}
