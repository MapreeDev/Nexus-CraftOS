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
 * A placa de video (WebGPU). Uma sessao por computador, cada uma num processo (nexus-gpu.jar), aqui ou num
 * relay na maquina da placa (gpu.url). Pedidos do computador (handle), presos a quem abriu:
 * <pre>
 * /gpu/open               "chave nome da placa"
 * /gpu/b?k=CHAVE&amp;...      corpo: comandos; resposta: erros, leituras e o quadro (ver GpuHost)
 * /gpu/close?k=CHAVE
 * </pre>
 */
public final class Gpu implements AutoCloseable {
    static final int MAX_BODY = 8 << 20;
    private static final Pattern TARGET = Pattern.compile("/gpu/(b|close)\\?k=([0-9a-f]{32})((?:&[a-z]=[0-9a-zx,]*){0,6})");
    private static final int MAX_PENDING = 3, OPEN_TIMEOUT = 20_000;
    /** rede interna: passou disso, a maquina da placa esta fora, e a pagina precisa saber logo */
    private static final int CONNECT_TIMEOUT = 700;
    private static final String CLOSED = "a sess\u00e3o da placa fechou";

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
    private final Set<Long> remote = ConcurrentHashMap.newKeySet(); // quem abriu uma sessao no outro relay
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
        if (body.length > MAX_BODY) return done(413, "pedido grande demais");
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
        if (!m.matches()) return done(target.matches("(?s)/gpu/(b|close)\\b.*") ? 400 : 404, "pedido inv\u00e1lido");
        var s = sessions.get(m.group(2));
        if (s == null || s.computer != computer) return done(404, CLOSED);
        s.seen = System.currentTimeMillis();
        if (m.group(1).equals("close")) {
            close(s, "o programa saiu");
            return done(200, "ok");
        }
        if (s.open && !s.child.running()) {
            close(s, "o processo saiu");
            return done(410, CLOSED);
        }
        if (s.pending >= MAX_PENDING) return done(429, "pedidos demais");
        return ask(s, "/b?" + m.group(3).replaceFirst("^&", ""), body, config.timeout()).thenApply(r -> {
            synchronized (this) {
                if (r.status() == 410 || r.status() == 502) close(s, "a placa parou");
            }
            return r;
        });
    }

    /** um pedido ao processo, com teto de tempo: se estourar, o processo morre */
    private CompletableFuture<Reply> ask(Session s, String path, byte[] body, int millis) {
        s.pending++;
        var child = s.child;
        // quem chama e a thread de um computador: nem iniciar o processo nem escrever nele pode segura-la
        return CompletableFuture.supplyAsync(() -> child.request(path, body), workers).thenCompose(f -> f).orTimeout(millis, TimeUnit.MILLISECONDS).exceptionally(e -> {
            child.kill();
            synchronized (this) {
                close(s, "travou");
            }
            return Reply.text(410, "a placa demorou demais: sess\u00e3o encerrada");
        }).thenApply(r -> {
            synchronized (this) {
                s.pending--;
                s.seen = System.currentTimeMillis();
            }
            return r;
        });
    }

    private CompletableFuture<Reply> open(long computer) {
        if (!config.enabled()) return done(403, "WebGPU desligado no servidor (gpu.enabled em config/nexus-relay.properties)");
        if (config.jar().isEmpty() || !Files.isRegularFile(Path.of(config.jar()))) {
            return done(502, "falta o nexus-gpu.jar: aponte gpu.jar em config/nexus-relay.properties");
        }
        closeLocal(computer);
        if (sessions.size() >= config.sessions()) return done(429, "a placa j\u00e1 est\u00e1 em uso (limite de " + config.sessions() + " sess\u00f5es)");
        var s = new Session();
        s.computer = computer;
        s.seen = System.currentTimeMillis();
        var bytes = new byte[16];
        random.nextBytes(bytes);
        s.key = HexFormat.of().formatHex(bytes);
        s.child = new Child(List.of(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx" + config.heap() + "m", "-Xss512k", "-XX:+UseSerialGC", "-XX:TieredStopAtLevel=1",
                "-XX:ReservedCodeCacheSize=32m", "-Djava.awt.headless=true",
                "--enable-native-access=ALL-UNNAMED", "-jar", config.jar(), "" + config.memory()), Long.MAX_VALUE / 2, "processo da placa");
        sessions.put(s.key, s);
        log.accept("nexus-relay: computador " + computer + " abriu a placa");
        return ask(s, "/ok", new byte[0], OPEN_TIMEOUT).thenApply(r -> {
            synchronized (this) {
                if (r.status() == 200 && sessions.containsKey(s.key)) {
                    s.open = true;
                    return Reply.text(200, s.key + " " + new String(r.body(), StandardCharsets.UTF_8));
                }
                close(s, "n\u00e3o abriu");
                var why = new String(r.body(), StandardCharsets.UTF_8);
                return Reply.text(502, "a placa n\u00e3o abriu: " + why);
            }
        });
    }

    /** gpu.url: o mesmo pedido no relay da placa, com o segredo e o id do computador */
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
                // sem o endereco na mensagem: ela vai ate o computador
                log.accept("nexus-relay: a m\u00e1quina da placa n\u00e3o respondeu: " + e.getClass().getSimpleName());
                return Reply.text(502, "a m\u00e1quina da placa n\u00e3o respondeu");
            }
        }, workers);
    }

    /** o computador foi desligado */
    public void closeComputer(long computer) {
        if (config.url().isEmpty()) closeLocal(computer);
        else if (remote.remove(computer)) forward(computer, "/gpu/drop", new byte[0]);
    }

    private synchronized void closeLocal(long computer) {
        for (var s : List.copyOf(sessions.values())) if (s.computer == computer) close(s, "computador desligado ou sess\u00e3o nova");
    }

    private synchronized void close(Session s, String why) {
        if (!sessions.remove(s.key, s)) return;
        log.accept("nexus-relay: computador " + s.computer + " fechou a placa (" + why + ")");
        workers.execute(s.child::close); // fechar espera o processo sair
    }

    private synchronized void reap() {
        long limit = System.currentTimeMillis() - idleMillis;
        for (var s : List.copyOf(sessions.values())) {
            if (s.open && s.pending == 0 && s.seen < limit) close(s, "o computador parou de pedir");
        }
    }

    synchronized List<Child> processes() {
        return sessions.values().stream().map(s -> s.child).toList();
    }

    @Override
    public void close() {
        synchronized (this) {
            for (var s : List.copyOf(sessions.values())) close(s, "relay encerrado");
        }
        timer.shutdownNow();
        workers.close(); // o processo da placa nao sai antes dos filhos
    }

    /**
     * O pedido por HTTP, na porta do relay. Com gpu.token, so quem o tem (o mod de outro servidor); sem ele, so
     * esta maquina. O id e o que o pedido declara.
     */
    public void control(HttpExchange x) throws IOException {
        var given = String.valueOf(x.getRequestHeaders().getFirst("Authorization"));
        boolean allowed = config.token().isEmpty() ? x.getRemoteAddress().getAddress().isLoopbackAddress()
                : MessageDigest.isEqual(given.getBytes(StandardCharsets.UTF_8), ("Bearer " + config.token()).getBytes(StandardCharsets.UTF_8));
        var u = x.getRequestURI();
        var query = String.valueOf(u.getRawQuery());
        var id = Pattern.compile("(?:^|&)id=(\\d{1,9})(?:&|$)").matcher(query);
        // id e n sao do transporte; o resto e o pedido
        var rest = query.equals("null") ? "" : String.join("&", Arrays.stream(query.split("&"))
                .filter(p -> !p.startsWith("id=") && !p.startsWith("n=")).toList());
        CompletableFuture<Reply> answer;
        if (!allowed) answer = done(403, "sem permiss\u00e3o");
        else if (!id.find()) answer = done(400, "falta o id");
        else answer = handle(Long.parseLong(id.group(1)), u.getRawPath() + (rest.isEmpty() ? "" : "?" + rest),
                x.getRequestBody().readNBytes(MAX_BODY + 1));
        // responde depois, sem prender uma thread enquanto a placa trabalha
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
