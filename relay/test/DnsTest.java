package dev.mapree.nexusrelay;

import java.nio.file.*;
import java.util.*;

/** relay/test.sh ; the game network's DNS: ownership, contention, reserved names, limits, abandonment and disk */
public final class DnsTest {
    static final long DAY = 24L * 3600 * 1000;

    public static void main(String[] args) throws Exception {
        var dir = Files.createTempDirectory("dns");
        var file = dir.resolve("dns.txt");
        var now = new long[] {1_000_000};
        var names = new Names(file, () -> now[0]);
        var a = new DnsApi(() -> 4, names);
        var b = new DnsApi(() -> 9, names);
        check(a.getNames()[0].equals("nexus_dns"), "global name");

        // the number comes from the mod: register only takes a name and a port
        ok(a.register("Zap", 80));
        check(one(b.lookup("zap")).equals(Map.of("name", "zap", "id", 4, "port", 80, "up", true)), one(b.lookup("zap")).toString());
        check(one(b.lookup("ZAP.local")).get("id").equals(4), "uppercase and .local");

        // ownership: whoever registered first; only the owner changes, releases or takes down
        refused(b.register("zap", 81), "EEXIST");
        refused(b.register("ZaP.LOCAL", 81), "EEXIST");
        refused(b.unregister("zap"), "EACCES");
        refused(b.down("zap"), "EACCES");
        refused(b.lookup("nada"), "ENOTFOUND");
        refused(a.unregister("nada"), "ENOTFOUND");
        ok(a.register("zap", 8080));
        check(one(a.lookup("zap")).get("port").equals(8080), "the owner changes the port");

        for (var bad : new String[] {"", "a b", "a.b", "a_b", "a/b", "\u00e9", "a".repeat(33), "pc7", "PC0", "localhost", "LocalHost.local", ".local"}) {
            refused(a.register(bad, 80), "EINVAL");
        }
        ok(a.register("a".repeat(32), 1));
        ok(a.register("pc-1", 65535));
        refused(a.register("x", 0), "EINVAL");
        refused(a.register("x", 65536), "EINVAL");

        // down: ownership stays
        ok(a.down("zap"));
        check(one(b.lookup("zap")).get("up").equals(false), "down");
        refused(b.register("zap", 80), "EEXIST");
        ok(a.register("zap", 80));
        a.shutdown(); // computer powered off
        check(one(b.lookup("zap")).get("up").equals(false), "powered off");

        // the disk keeps it; after a restart, everything is down and keeps the same owners
        var again = new Names(file, () -> now[0]);
        var c = new DnsApi(() -> 9, again);
        check(one(c.lookup("zap")).equals(Map.of("name", "zap", "id", 4, "port", 80, "up", false)), one(c.lookup("zap")).toString());
        refused(c.register("zap", 80), "EEXIST");
        check(list(c.list()).size() == 3, "list " + list(c.list()));
        Files.writeString(file, "lixo\nzap 4 80 " + now[0] + "\nRUIM 1 1 1\nzap2 x 80 1\n");
        check(list(new DnsApi(() -> 1, new Names(file, () -> now[0])).list()).size() == 1, "broken line is left out");

        // abandonment: 30 days down; a name that is up does not expire
        var t = new Names(dir.resolve("t.txt"), () -> now[0]);
        var d = new DnsApi(() -> 4, t);
        var e = new DnsApi(() -> 9, t);
        ok(d.register("velho", 80));
        ok(d.register("vivo", 80));
        ok(d.down("velho"));
        now[0] += 29 * DAY;
        refused(e.register("velho", 80), "EEXIST");
        now[0] += 2 * DAY;
        refused(e.register("vivo", 80), "EEXIST");
        ok(e.register("velho", 80));
        d.shutdown(); // "vivo" goes down now: the 30 days count from here
        now[0] += 29 * DAY;
        refused(e.register("vivo", 80), "EEXIST");
        now[0] += 2 * DAY;
        refused(e.lookup("vivo"), "ENOTFOUND");
        // the owner asks for release
        ok(e.unregister("velho"));
        ok(d.register("velho", 80));

        // limits per computer and in total
        var full = new Names(dir.resolve("f.txt"), () -> now[0]);
        var f = new DnsApi(() -> 1, full);
        for (int i = 0; i < Names.PER_COMPUTER; i++) ok(f.register("n" + i, 80));
        refused(f.register("mais", 80), "ENOSPC");
        ok(f.register("n0", 81));
        for (int i = Names.PER_COMPUTER; i < Names.TOTAL; i++) check(full.register(100 + i, "m" + i, 80) == null, "early " + i);
        check("ENOSPC".equals(full.register(9999, "cheio", 80)), "sem teto total");
        System.out.println("dns OK");
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    static void ok(Object[] r) {
        check(r.length == 1 && Boolean.TRUE.equals(r[0]), "recusado: " + Arrays.toString(r));
    }

    static Map<?, ?> one(Object[] r) {
        check(r.length == 1 && r[0] != null, "recusado: " + Arrays.toString(r));
        return (Map<?, ?>) r[0];
    }

    static List<?> list(Object[] r) {
        check(r.length == 1, "recusado: " + Arrays.toString(r));
        return (List<?>) r[0];
    }

    static void refused(Object[] r, String code) {
        check(r.length == 3 && r[0] == null && code.equals(r[1]) && !((String) r[2]).isEmpty(), code + ": " + Arrays.toString(r));
    }
}
