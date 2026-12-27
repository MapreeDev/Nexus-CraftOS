package dev.mapree.nexusrelay;

import java.util.*;

/**
 * Videos do disco dos computadores, em pedacos, so na memoria. Tetos: 8 MiB cada, 16 MiB e 4 ao todo (o
 * usado ha mais tempo sai para o novo entrar) e 5 minutos parado.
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

    private final Map<String, Upload> all = new LinkedHashMap<>(8, 0.75f, true); // o primeiro e o usado ha mais tempo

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
            return Reply.text(400, "pedido inv\u00e1lido");
        }
        // a resposta se perdeu e o pedaco veio de novo: ja esta aqui
        System.arraycopy(piece, 0, u.data, at, piece.length);
        u.received = Math.max(u.received, at + piece.length);
        return Reply.text(200, "ok");
    }

    /** o video inteiro; null: nao chegou tudo (partial) ou nao ha mais */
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
        return Reply.text(404, "o envio do v\u00eddeo venceu");
    }
}
