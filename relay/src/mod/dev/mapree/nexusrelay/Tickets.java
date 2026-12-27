package dev.mapree.nexusrelay;

import java.security.SecureRandom;
import java.util.*;
import java.util.function.LongSupplier;

/** Bilhetes de identidade pendentes, so na memoria: valem 60 s e uma vez, num computador so. */
final class Tickets {
    static final int PER_COMPUTER = 4, TOTAL = 256;
    private static final long TTL_MILLIS = 60_000;

    record Ticket(int client, int server, String uuid, String name, String challenge, long expires) {}

    private final Map<String, Ticket> pending = new HashMap<>();
    private final SecureRandom random = new SecureRandom();
    private final LongSupplier clock;

    Tickets(LongSupplier clock) {
        this.clock = clock;
    }

    /** null: teto de pendentes deste computador ou do servidor */
    synchronized String issue(int client, int server, String uuid, String name, String challenge) {
        purge();
        if (pending.size() >= TOTAL || pending.values().stream().filter(t -> t.client() == client).count() >= PER_COMPUTER) return null;
        var bytes = new byte[16];
        random.nextBytes(bytes);
        var token = HexFormat.of().formatHex(bytes);
        pending.put(token, new Ticket(client, server, uuid, name, challenge, clock.getAsLong() + TTL_MILLIS));
        return token;
    }

    /** queima e devolve o bilhete, so para o computador a quem ele se destina; senao null */
    synchronized Ticket redeem(String token, int server) {
        purge();
        var ticket = pending.get(token);
        if (ticket == null || ticket.server() != server) return null;
        pending.remove(token);
        return ticket;
    }

    private void purge() {
        long now = clock.getAsLong();
        pending.values().removeIf(t -> t.expires() <= now);
    }
}
