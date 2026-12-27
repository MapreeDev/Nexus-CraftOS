package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.*;

/**
 * O processo de conversao: nasce no primeiro pedido e sai quando fica parado ou
 * quando a entrada fecha (o que tambem acontece se o servidor morrer).
 * Pedido: "id caminho\n", ou "id caminho tamanho\n" + bytes do corpo. Resposta: "id status tamanho\n" + bytes.
 */
public final class Child implements AutoCloseable {
    private final List<String> command;
    private final String name;
    private final long idleMillis;
    private final Map<Long, CompletableFuture<Reply>> waiting = new HashMap<>();
    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor(r -> daemon(r, "nexus-relay-idle"));
    private volatile Process process; // lido sem trava: escrever num processo travado segura a trava
    private long seq, lastUse;

    public Child(Path jar, Path cache) {
        this(jar, cache, 5 * 60_000);
    }

    Child(Path jar, Path cache, long idleMillis) {
        this(List.of(Path.of(System.getProperty("java.home"), "bin", "java").toString(),
                "-Xmx320m", "-Xss1m", "-XX:+UseSerialGC", "-XX:TieredStopAtLevel=4",
                "-Dnexusrelay.cache=" + cache, "-cp", jar.toString(), Boot.class.getName(), "--pipe"), idleMillis, "conversor de v\u00eddeo");
    }

    /** qualquer processo Java que fale o mesmo cano (o do Doom tambem) */
    Child(List<String> command, long idleMillis, String name) {
        this.command = command;
        this.name = name;
        this.idleMillis = idleMillis;
        long every = Math.max(100, idleMillis / 10);
        timer.scheduleWithFixedDelay(this::reap, every, every, TimeUnit.MILLISECONDS);
    }

    public CompletableFuture<Reply> request(String path) {
        return request(path, null);
    }

    /** com corpo (a placa): a linha leva o tamanho e os bytes vem em seguida */
    public synchronized CompletableFuture<Reply> request(String path, byte[] body) {
        var f = new CompletableFuture<Reply>();
        try {
            if (process == null || !process.isAlive()) start();
            long id = ++seq;
            waiting.put(id, f);
            lastUse = System.currentTimeMillis();
            var out = process.getOutputStream();
            out.write((id + " " + path + (body == null ? "" : " " + body.length) + "\n").getBytes(StandardCharsets.UTF_8));
            if (body != null) out.write(body);
            out.flush();
        } catch (IOException e) {
            f.complete(Reply.text(502, "O " + name + " n\u00e3o iniciou: " + e.getMessage()));
        }
        return f;
    }

    boolean running() {
        var p = process;
        return p != null && p.isAlive();
    }

    private void start() throws IOException {
        boolean windows = System.getProperty("os.name").startsWith("Windows");
        List<String> cmd = new ArrayList<>();
        if (!windows && Files.isExecutable(Path.of("/usr/bin/nice"))) cmd.addAll(List.of("/usr/bin/nice", "-n", "10"));
        cmd.addAll(command);
        var p = new ProcessBuilder(cmd).redirectError(ProcessBuilder.Redirect.INHERIT).start();
        if (windows) {
            new ProcessBuilder("powershell", "-NoProfile", "-Command",
                    "(Get-Process -Id " + p.pid() + ").PriorityClass='BelowNormal'")
                    .redirectOutput(ProcessBuilder.Redirect.DISCARD).redirectError(ProcessBuilder.Redirect.DISCARD).start();
        }
        process = p;
        daemon(() -> read(p), "nexus-relay-reader").start();
    }

    private void read(Process p) {
        try (var in = new DataInputStream(new BufferedInputStream(p.getInputStream()))) {
            while (true) {
                var head = new StringBuilder();
                for (int c = in.read(); c != '\n'; c = in.read()) {
                    if (c < 0) throw new EOFException();
                    head.append((char) c);
                }
                String[] h = head.toString().split(" ");
                byte[] body = in.readNBytes(Integer.parseInt(h[2]));
                CompletableFuture<Reply> f;
                synchronized (this) {
                    f = waiting.remove(Long.parseLong(h[0]));
                    lastUse = System.currentTimeMillis();
                }
                if (f != null) f.complete(new Reply(Integer.parseInt(h[1]), body, ""));
            }
        } catch (IOException | RuntimeException e) {
            p.destroy();
            List<CompletableFuture<Reply>> lost;
            synchronized (this) {
                if (process != p) return;
                process = null;
                lost = new ArrayList<>(waiting.values());
                waiting.clear();
            }
            lost.forEach(f -> f.complete(Reply.text(502, "O " + name + " parou")));
        }
    }

    private synchronized void reap() {
        if (process != null && waiting.isEmpty() && System.currentTimeMillis() - lastUse > idleMillis) stop();
    }

    private synchronized void stop() {
        if (process == null) return;
        var p = process;
        try {
            p.getOutputStream().close();
            if (!p.waitFor(3, TimeUnit.SECONDS)) p.destroyForcibly();
        } catch (IOException | InterruptedException e) {
            p.destroyForcibly();
        }
    }

    /** travou: nada de esperar a saida limpa */
    void kill() {
        var p = process;
        if (p != null) p.destroyForcibly();
    }

    @Override
    public void close() {
        timer.shutdownNow();
        stop();
    }

    private static Thread daemon(Runnable r, String name) {
        var t = new Thread(r, name);
        t.setDaemon(true);
        return t;
    }
}
