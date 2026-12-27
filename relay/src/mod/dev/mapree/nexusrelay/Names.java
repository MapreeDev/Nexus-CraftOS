package dev.mapree.nexusrelay;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.function.LongSupplier;
import java.util.regex.Pattern;

/**
 * Central registry of the game network's DNS: name.local -> computer and port. A name belongs to whoever
 * registered it first; only the owner changes, releases or marks it offline. Kept in a file of the
 * server, one line per name: "name owner port seen". A name offline for 30 days is released.
 */
final class Names {
    static final int PER_COMPUTER = 8, TOTAL = 512;
    private static final long TTL_MILLIS = 30L * 24 * 3600 * 1000;
    private static final Pattern LABEL = Pattern.compile("[a-z0-9-]{1,32}");
    private static final Pattern RESERVED = Pattern.compile("pc[0-9]+|localhost");

    record Entry(int owner, int port, long seen) {}

    private final Map<String, Entry> names = new TreeMap<>();
    private final Set<String> up = new HashSet<>(); // in memory only: after a restart nobody is online
    private final Path file;
    private final LongSupplier clock;

    Names(Path file, LongSupplier clock) {
        this.file = file;
        this.clock = clock;
        if (!Files.exists(file)) return;
        try {
            for (var line : Files.readAllLines(file, StandardCharsets.UTF_8)) {
                var p = line.split(" ");
                if (p.length != 4 || !valid(p[0])) continue;
                try {
                    names.put(p[0], new Entry(Integer.parseInt(p[1]), Integer.parseInt(p[2]), Long.parseLong(p[3])));
                } catch (NumberFormatException e) {
                    // broken line: left out
                }
            }
        } catch (IOException e) {
            System.out.println("nexus-relay: could not read " + file + ": " + e);
        }
    }

    /** "Zap.local" -> "zap" */
    static String label(String name) {
        var s = name.toLowerCase(Locale.ROOT);
        return s.endsWith(".local") ? s.substring(0, s.length() - 6) : s;
    }

    private static boolean valid(String label) {
        return LABEL.matcher(label).matches() && !RESERVED.matcher(label).matches();
    }

    /** null, or the refusal code */
    synchronized String register(int owner, String name, int port) {
        purge();
        var label = label(name);
        if (!valid(label) || port < 1 || port > 65535) return "EINVAL";
        var old = names.get(label);
        if (old != null && old.owner() != owner) return "EEXIST";
        if (old == null && (names.size() >= TOTAL
                || names.values().stream().filter(e -> e.owner() == owner).count() >= PER_COMPUTER)) return "ENOSPC";
        names.put(label, new Entry(owner, port, clock.getAsLong()));
        up.add(label);
        save();
        return null;
    }

    /** the owner releases the name, or only marks it offline; null, or the refusal code */
    synchronized String release(int owner, String name, boolean forget) {
        purge();
        var label = label(name);
        var e = names.get(label);
        if (e == null) return "ENOTFOUND";
        if (e.owner() != owner) return "EACCES";
        up.remove(label);
        if (forget) names.remove(label);
        else names.put(label, new Entry(owner, e.port(), clock.getAsLong()));
        save();
        return null;
    }

    /** the computer shut down */
    synchronized void offline(int owner) {
        var mine = names.entrySet().stream().filter(e -> e.getValue().owner() == owner && up.contains(e.getKey()))
                .map(Map.Entry::getKey).toList();
        for (var label : mine) release(owner, label, false);
    }

    /** null: it does not exist */
    synchronized Map<String, Object> lookup(String name) {
        purge();
        var label = label(name);
        var e = names.get(label);
        return e == null ? null : view(label, e);
    }

    synchronized List<Map<String, Object>> list() {
        purge();
        return names.entrySet().stream().map(e -> view(e.getKey(), e.getValue())).toList();
    }

    private Map<String, Object> view(String label, Entry e) {
        return Map.of("name", label, "id", e.owner(), "port", e.port(), "up", up.contains(label));
    }

    private void purge() {
        long now = clock.getAsLong();
        for (var label : up) names.computeIfPresent(label, (k, e) -> new Entry(e.owner(), e.port(), now));
        names.values().removeIf(e -> now - e.seen() >= TTL_MILLIS);
    }

    private void save() {
        var out = new StringBuilder();
        names.forEach((label, e) -> out.append(label).append(' ').append(e.owner()).append(' ')
                .append(e.port()).append(' ').append(e.seen()).append('\n'));
        try {
            var tmp = file.resolveSibling(file.getFileName() + ".tmp");
            Files.writeString(tmp, out, StandardCharsets.UTF_8);
            Files.move(tmp, file, StandardCopyOption.REPLACE_EXISTING, StandardCopyOption.ATOMIC_MOVE);
        } catch (IOException e) {
            System.out.println("nexus-relay: could not write " + file + ": " + e);
        }
    }
}
