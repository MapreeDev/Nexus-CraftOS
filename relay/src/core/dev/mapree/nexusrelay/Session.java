package dev.mapree.nexusrelay;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.*;

/** A video being played: a thread decodes and converts pieces, a few ahead of the player. */
final class Session {
    static final int SECS = 2, GROUP = 10, AHEAD = 5;
    private static final int AUDIO = 6000 * SECS; // DFPWM at 48 kHz = 6000 bytes/s

    final Clip clip;
    volatile long used = System.currentTimeMillis();
    private final int[][] sizes;
    private final int start;
    private final Tone tone;
    private final Map<Integer, byte[]> chunks = new HashMap<>();
    private int wanted;
    private Integer end;
    private String error;
    private volatile boolean dead;

    Session(Clip clip, int[][] sizes, int start, Tone tone) {
        this.clip = clip;
        this.sizes = sizes;
        this.start = start;
        this.tone = tone;
        var t = new Thread(this::work, "sessao");
        t.setDaemon(true);
        t.start();
    }

    private void work() {
        int k = 0;
        try (var video = clip.video(sizes, start); var sound = clip.audio(start)) {
            var audio = sound == null ? video : sound;
            var dfpwm = new Dfpwm();
            var still = video == null ? still() : null;
            for (; ; k++) {
                synchronized (this) {
                    while (!dead && k >= wanted + AHEAD) wait(1000);
                    if (dead) return;
                }
                while (!dead && video != null && video.frames.size() < Media.FPS * SECS && !video.eof) video.pump();
                while (!dead && audio.audio.size() < AUDIO * 8 && !audio.eof) audio.pump();
                if (dead) return;
                if (video == null ? audio.audio.size() < 8 : video.frames.isEmpty()) break;
                byte[] pcm = tone.apply(audio.audio.take(Math.min(AUDIO * 8, audio.audio.size() / 8 * 8)));
                // a cover does not move: 1 frame per second is enough
                byte[] chunk = video == null ? chunk(Collections.nCopies((pcm.length + Media.RATE - 1) / Media.RATE, still), 1, dfpwm.encode(pcm, pcm.length))
                        : chunk(next(video), Media.FPS, dfpwm.encode(pcm, pcm.length));
                synchronized (this) {
                    chunks.put(k, chunk);
                    chunks.keySet().removeIf(i -> i < wanted - AHEAD);
                    notifyAll();
                }
            }
            if (k == 0) throw new IOException(Msg.of("video_no_data", "The video has no data"));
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

    private byte[][] still() {
        byte[] image = null;
        try {
            image = clip.cover();
        } catch (IOException e) {
            System.err.println("[nexus-relay] " + e.getMessage()); // plays without it
        }
        var out = new byte[sizes.length][];
        for (int i = 0; i < sizes.length; i++) out[i] = Cover.frame(image, sizes[i][0], sizes[i][1]);
        return out;
    }

    private static List<byte[][]> next(Media video) {
        List<byte[][]> frames = new ArrayList<>();
        while (frames.size() < Media.FPS * SECS && !video.frames.isEmpty()) frames.add(video.frames.poll());
        return frames;
    }

    // "frames fps group sound_bytes bytes_per_size...\n" + sound + blocks
    private byte[] chunk(List<byte[][]> frames, int fps, byte[] sound) {
        var body = new ByteArrayOutputStream();
        var head = new StringBuilder(frames.size() + " " + fps + " " + GROUP + " " + sound.length);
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
            return Reply.text(end != null && error == null ? 410 : 502, error == null ? Msg.of("session_ended", "The video ended") : error);
        }
    }

    synchronized void close() {
        dead = true;
        notifyAll();
    }
}
