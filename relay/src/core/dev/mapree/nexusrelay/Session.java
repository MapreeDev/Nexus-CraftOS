package dev.mapree.nexusrelay;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** Um video tocando: uma thread decodifica e converte pedacos, poucos a frente do jogador. */
final class Session {
    static final int SECS = 2, GROUP = 10, AHEAD = 5;
    private static final int AUDIO = 6000 * SECS; // DFPWM a 48 kHz = 6000 bytes/s

    final YouTube.Info info;
    volatile long used = System.currentTimeMillis();
    private final int[][] sizes;
    private final int start;
    private final Map<Integer, byte[]> chunks = new HashMap<>();
    private int wanted;
    private Integer end;
    private String error;
    private volatile boolean dead;

    Session(YouTube.Info info, int[][] sizes, int start) {
        this.info = info;
        this.sizes = sizes;
        this.start = start;
        var t = new Thread(this::work, "sessao");
        t.setDaemon(true);
        t.start();
    }

    private void work() {
        boolean muxed = info.audio() == null || info.audio().equals(info.video());
        int k = 0;
        try (var video = new Media(info.video(), sizes, muxed, start, info.userAgent());
             var sound = muxed ? null : new Media(info.audio(), new int[0][], true, start, info.userAgent())) {
            var audio = sound == null ? video : sound;
            var dfpwm = new Dfpwm();
            for (; ; k++) {
                synchronized (this) {
                    while (!dead && k >= wanted + AHEAD) wait(1000);
                    if (dead) return;
                }
                while (!dead && video.frames.size() < Media.FPS * SECS && !video.eof) video.pump();
                while (!dead && audio.audio.size() < AUDIO * 8 && !audio.eof) audio.pump();
                if (dead) return;
                if (video.frames.isEmpty()) break;
                byte[] pcm = audio.audio.take(Math.min(AUDIO * 8, audio.audio.size() / 8 * 8));
                byte[] chunk = chunk(video, dfpwm.encode(pcm, pcm.length));
                synchronized (this) {
                    chunks.put(k, chunk);
                    chunks.keySet().removeIf(i -> i < wanted - AHEAD);
                    notifyAll();
                }
            }
            if (k == 0) throw new IOException("v\u00eddeo sem dados");
        } catch (Throwable e) {
            synchronized (this) {
                error = e.getMessage() == null ? e.toString() : e.getMessage();
            }
            System.err.println("[nexus-relay] " + error);
        } finally {
            synchronized (this) {
                end = k;
                notifyAll();
            }
        }
    }

    // "quadros fps grupo bytes_de_som bytes_por_tamanho...\n" + som + blocos
    private byte[] chunk(Media video, byte[] sound) {
        List<byte[][]> frames = new ArrayList<>();
        while (frames.size() < Media.FPS * SECS && !video.frames.isEmpty()) frames.add(video.frames.poll());
        var body = new ByteArrayOutputStream();
        var head = new StringBuilder(frames.size() + " " + Media.FPS + " " + GROUP + " " + sound.length);
        body.writeBytes(sound);
        for (int i = 0; i < sizes.length; i++) {
            int before = body.size(), si = i;
            for (int g = 0; g < frames.size(); g += GROUP) {
                var group = frames.subList(g, Math.min(frames.size(), g + GROUP)).stream().map(f -> f[si]).toList();
                body.writeBytes(Encoder.encode(group, sizes[i][0], sizes[i][1]));
            }
            head.append(' ').append(body.size() - before);
        }
        var out = new ByteArrayOutputStream();
        out.writeBytes(head.append('\n').toString().getBytes(StandardCharsets.UTF_8));
        out.writeBytes(body.toByteArray());
        return out.toByteArray();
    }

    Reply get(int k) throws InterruptedException {
        used = System.currentTimeMillis();
        synchronized (this) {
            wanted = Math.max(wanted, k);
            notifyAll();
            long limit = System.currentTimeMillis() + 20_000;
            while (!chunks.containsKey(k) && end == null && !dead && System.currentTimeMillis() < limit) wait(1000);
            byte[] d = chunks.get(k);
            if (d != null) return new Reply(200, d, "application/octet-stream");
            return Reply.text(end != null && error == null ? 410 : 502, error == null ? "fim" : error);
        }
    }

    synchronized void close() {
        dead = true;
        notifyAll();
    }
}
