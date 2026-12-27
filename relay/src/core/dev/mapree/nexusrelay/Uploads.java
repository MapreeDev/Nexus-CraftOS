package dev.mapree.nexusrelay;

import java.util.*;

/**
 * Videos uploaded from the computers' disks, in pieces, kept in memory only. Limits: 8 MiB each, 16 MiB and 4 in all (the
 * least recently used makes room for a new one) and 5 minutes idle.
 */
final class Uploads {
    static final int LARGEST = 8 << 20, PIECE = 128 << 10;
    private static final int TOTAL = 16 << 20, COUNT = 4, IDLE_MILLIS = 5 * 60_000;

    private static final class Upload {
        final byte[] data;
        int received;
        long used;

        Upload(int size) {
            data = new byte[size];
        }
    }

    private final Map<String, Upload> all = new LinkedHashMap<>(8, 0.75f, true); // the first one is the least recently used

    synchronized void add(String id, int size) {
        int total = all.values().stream().mapToInt(u -> u.data.length).sum();
        for (var i = all.values().iterator(); i.hasNext() && (all.size() >= COUNT || total + size > TOTAL); ) {
            total -= i.next().data.length;
            i.remove();
        }
        var u = new Upload(size);
        u.used = System.currentTimeMillis();
        all.put(id, u);
    }

    synchronized Reply put(String id, int at, byte[] piece) {
        var u = all.get(id);
        if (u == null) return gone();
        u.used = System.currentTimeMillis();
        if (piece == null || piece.length > PIECE || at > u.received || (long) at + piece.length > u.data.length) {
            return Reply.text(400, Msg.of("invalid_request", "invalid request"));
        }
        // the reply was lost and the piece came again: it is already here
        System.arraycopy(piece, 0, u.data, at, piece.length);
        u.received = Math.max(u.received, at + piece.length);
        return Reply.text(200, "ok");
    }

    /** the whole video; null: not all of it arrived (partial) or it is gone */
    synchronized byte[] get(String id) {
        var u = all.get(id);
        if (u == null || u.received < u.data.length) return null;
        u.used = System.currentTimeMillis();
        return u.data;
    }

    synchronized boolean has(String id) {
        return all.containsKey(id);
    }

    synchronized void reap() {
        all.values().removeIf(u -> System.currentTimeMillis() - u.used > IDLE_MILLIS);
    }

    static Reply gone() {
        return Reply.text(404, Msg.of("upload_expired", "The video upload expired"));
    }
}
