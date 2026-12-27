package dev.mapree.nexusrelay;

import dan200.computercraft.shared.computer.core.ServerComputer;
import dan200.computercraft.shared.computer.menu.ComputerMenu;

import java.nio.file.*;
import java.util.*;

/** relay/test.sh ; the game is fake, with the same method names as Minecraft and CC */
public final class PlayersTest {
    public static class Level {
        final Server server;
        Level(Server server) { this.server = server; }
        public Server getServer() { return server; }
    }

    public static class Server {
        public final List<Player> online = new ArrayList<>();
        public PlayerList getPlayerList() { return new PlayerList(this); }
    }

    public static class PlayerList {
        final Server server;
        PlayerList(Server server) { this.server = server; }
        public List<Player> getPlayers() { return server.online; }
    }

    public record Profile(String getName) {}

    public static class Player {
        public Object containerMenu = new Object();
        final UUID id = UUID.randomUUID();
        final String name;
        Level level;
        double x, y, z;
        boolean spectator;
        Player(String name, Level level, double x) { this.name = name; this.level = level; this.x = x; this.y = 64.5; this.z = 0.5; }
        public UUID getUUID() { return id; }
        public Profile getGameProfile() { return new Profile(name); }
        public Level level() { return level; }
        public double getX() { return x; }
        public double getY() { return y; }
        public double getZ() { return z; }
        public boolean isSpectator() { return spectator; }
    }

    public static class Pos {
        public int getX() { return 0; }
        public int getY() { return 64; }
        public int getZ() { return 0; }
    }

    public static class Screen implements ComputerMenu {
        final ServerComputer computer;
        boolean broken;
        Screen(ServerComputer computer) { this.computer = computer; }
        @Override
        public ServerComputer getComputer() {
            if (broken) throw new UnsupportedOperationException();
            return computer;
        }
    }

    public record NotAComputer(ServerComputer getComputer) {}

    // like CC's ComputerSystem: a non-public class, with the computer in a private field
    static final class FakeSystem {
        private final ServerComputer computer = new ServerComputer();
        final Level level;
        FakeSystem(Level level) { this.level = level; }
        public Level getLevel() { return level; }
        public Pos getPosition() { return new Pos(); }
        int id = 1;
        public int getID() { return id; }
    }

    static final class Changed {
        final Level level;
        Changed(Level level) { this.level = level; }
        public Level getLevel() { return level; }
        public Pos getPosition() { return new Pos(); }
    }

    static final List<String> EVENTS = new ArrayList<>();

    public static void main(String[] args) throws Exception {
        var server = new Server();
        var world = new Level(server);
        var nether = new Level(server);
        var system = new FakeSystem(world);
        var api = new PlayersApi(system, (n, a) -> EVENTS.add(n + " " + a[1]), true, new Tickets(() -> 0));
        check(api.getNames()[0].equals("nexus_players"), "global name");

        var ana = new Player("ana", world, 3.9);
        var bia = new Player("bia", world, 40);
        var cid = new Player("cid", nether, 0.5);
        var eva = new Player("eva", world, 1);
        eva.spectator = true;
        server.online.addAll(List.of(ana, bia, cid, eva));

        check(names(api.list()).equals("ana bia cid eva"), "list " + names(api.list()));
        check(keys(api.list()).equals("name uuid"), "only the minimum: " + keys(api.list()));
        check(((Map<?, ?>) list(api.list()).get(0)).get("uuid").equals(ana.id.toString()), "uuid");

        // who has THIS computer's screen open
        check(names(api.using()).isEmpty(), "nobody");
        ana.containerMenu = new Screen(system.computer);
        bia.containerMenu = new Screen(new ServerComputer()); // another computer
        cid.containerMenu = new NotAComputer(system.computer); // another mod's screen
        check(names(api.using()).equals("ana"), "using " + names(api.using()));
        check(keys(api.using()).equals("name uuid"), keys(api.using()));

        check(names(api.near(8)).equals("ana"), "near " + names(api.near(8)));
        check(names(api.near(32)).equals("ana"), "another world and spectators stay out");
        check(keys(api.near(8)).equals("distance name uuid"), "coordinate leaked? " + keys(api.near(8)));
        check(((Map<?, ?>) list(api.near(8)).get(0)).get("distance").equals(3), "distance in whole blocks");
        for (double r : new double[] {0, -1, 32.5, Double.NaN, Double.POSITIVE_INFINITY}) refused(api.near(r), "32");

        // fail safe: never the wrong player
        var broken = new Screen(system.computer);
        broken.broken = true;
        bia.containerMenu = broken;
        refused(api.using(), "version");
        bia.containerMenu = new Object();
        var other = new PlayersApi(new Changed(world), (n, a) -> {}, true, new Tickets(() -> 0));
        refused(other.using(), "version");
        check(names(other.list()).equals("ana bia cid eva"), "list still works without the computer");

        // events: only after watch, every 10 ticks
        ticks(api, 20);
        check(EVENTS.isEmpty(), "events without watch " + EVENTS);
        api.watch();
        ticks(api, 20);
        check(EVENTS.isEmpty(), "those already there are not news " + EVENTS);
        var dan = new Player("dan", world, 2);
        server.online.add(dan);
        server.online.remove(cid);
        dan.containerMenu = new Screen(system.computer);
        ticks(api, 9);
        check(EVENTS.isEmpty(), "too early");
        ticks(api, 1);
        check(EVENTS.equals(List.of("nexus_player_join dan", "nexus_player_leave cid", "nexus_player_using dan")), EVENTS.toString());
        EVENTS.clear();
        ticks(api, 20);
        check(EVENTS.isEmpty(), "repeated " + EVENTS);
        dan.containerMenu = new Object();
        ticks(api, 10);
        dan.containerMenu = new Screen(system.computer);
        ticks(api, 10);
        check(EVENTS.equals(List.of("nexus_player_using dan")), "opened again " + EVENTS);

        // switched off by the owner
        var off = new PlayersApi(system, (n, a) -> EVENTS.add(n), false, new Tickets(() -> 0));
        EVENTS.clear();
        refused(off.list(), "players.enabled");
        refused(off.using(), "players.enabled");
        refused(off.near(8), "players.enabled");
        refused(off.ticket(2, "x"), "players.enabled");
        refused(off.redeem("x"), "players.enabled");
        off.watch();
        server.online.add(new Player("fim", world, 1));
        ticks(off, 20);
        check(EVENTS.isEmpty(), "switched-off sent an event");

        tickets();

        var file = Files.createTempFile("players", ".properties");
        check(PlayersApi.enabled(file.resolveSibling("no-such-file-" + UUID.randomUUID())), "on by default");
        check(PlayersApi.enabled(file), "on by default without the key");
        Files.writeString(file, "players.enabled=false\n");
        check(!PlayersApi.enabled(file), "false switches it off");
        Files.writeString(file, "players.enabled=nao\n");
        check(!PlayersApi.enabled(file), "when in doubt, off");
        Files.delete(file);
        System.out.println("players OK");
    }

    /** ID ticket: the server (another computer) knows who it is without trusting the client */
    static void tickets() {
        var server = new Server();
        var world = new Level(server);
        var now = new long[] {1_000_000};
        var store = new Tickets(() -> now[0]);
        var client = new FakeSystem(world);
        client.id = 10;
        var host = new FakeSystem(world);
        host.id = 20;
        var spy = new FakeSystem(world);
        spy.id = 30;
        var c = new PlayersApi(client, (n, a) -> {}, true, store);
        var h = new PlayersApi(host, (n, a) -> {}, true, store);
        var s = new PlayersApi(spy, (n, a) -> {}, true, store);
        var ana = new Player("ana", world, 1);
        var bia = new Player("bia", world, 2);
        server.online.addAll(List.of(ana, bia));

        refused(c.ticket(20, "d"), "nobody");
        ana.containerMenu = new Screen(client.computer);
        bia.containerMenu = new Screen(client.computer);
        refused(c.ticket(20, "d"), "more than one");
        bia.containerMenu = new Object();
        refused(c.ticket(-1, "d"), "server computer");
        refused(c.ticket(20, "d".repeat(65)), "64");
        refused(new PlayersApi(new Changed(world), (n, a) -> {}, true, store).ticket(20, "d"), "version");

        var t = token(c.ticket(20, "d".repeat(64)));
        check(t.matches("[0-9a-f]{32}") && !t.equals(token(c.ticket(20, "d"))), "ticket " + t);
        ana.containerMenu = new Object(); // the ticket keeps who it was at the time
        var wrong = s.redeem(t);
        refused(wrong, "invalid");
        check(Arrays.equals(wrong, s.redeem("0".repeat(32))), "the error reveals that the ticket exists");
        var who = one(h.redeem(t)); // the wrong computer did not burn it
        check(who.equals(Map.of("uuid", ana.id.toString(), "name", "ana", "from", 10, "challenge", "d".repeat(64))), who.toString());
        check(Arrays.equals(h.redeem(t), wrong), "reused");

        ana.containerMenu = new Screen(client.computer);
        var old = token(c.ticket(20, "d1"));
        now[0] += 59_999;
        var fresh = token(c.ticket(20, "d2"));
        check(one(h.redeem(old)).get("challenge").equals("d1"), "the challenge is the request's");
        now[0] += 60_000;
        check(Arrays.equals(h.redeem(fresh), wrong), "expired");

        // caps: 4 pending per computer, 256 in total
        for (int i = 0; i < Tickets.PER_COMPUTER; i++) token(c.ticket(20, ""));
        refused(c.ticket(20, ""), "pending");
        now[0] += 60_000;
        token(c.ticket(20, "")); // expired ones do not count
        var full = new Tickets(() -> 0);
        for (int i = 0; i < Tickets.TOTAL; i++) check(full.issue(i, 1, "u", "n", "") != null, "early " + i);
        check(full.issue(9999, 1, "u", "n", "") == null, "no total cap");
    }

    static String token(Object[] result) {
        check(result.length == 1, "refused: " + Arrays.toString(result));
        return (String) result[0];
    }

    static Map<?, ?> one(Object[] result) {
        check(result.length == 1, "refused: " + Arrays.toString(result));
        return (Map<?, ?>) result[0];
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }

    static void ticks(PlayersApi api, int n) {
        for (int i = 0; i < n; i++) api.update();
    }

    static List<?> list(Object[] result) {
        check(result.length == 1, "refused: " + Arrays.toString(result));
        return (List<?>) result[0];
    }

    static String names(Object[] result) {
        return String.join(" ", list(result).stream().map(p -> (String) ((Map<?, ?>) p).get("name")).toList());
    }

    static String keys(Object[] result) {
        return String.join(" ", new TreeSet<>(((Map<?, ?>) list(result).get(0)).keySet().stream().map(String::valueOf).toList()));
    }

    static void refused(Object[] result, String why) {
        check(result.length == 2 && result[0] == null && ((String) result[1]).contains(why), Arrays.toString(result));
    }
}
