package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaFunction;

import java.io.IOException;
import java.io.InputStream;
import java.lang.reflect.Method;
import java.nio.file.*;
import java.util.*;
import java.util.function.BiConsumer;

/**
 * Global nexus_players: who is in the game, read-only. Everything here runs on the
 * server thread: the functions are mainThread and update() comes from the computer's tick.
 *
 * Minecraft and the CC: Tweaked internals are not on the compile classpath, so
 * they are read by reflection, all here. If something changes in a new version, the answer is
 * "nil, reason": a player is only pointed out if their screen is, by identity, the
 * ServerComputer of this computer (the same test CC uses to send the terminal).
 */
public final class PlayersApi implements ILuaAPI {
    private static final String MENU = "dan200.computercraft.shared.computer.menu.ComputerMenu";
    private static final String COMPUTER = "dan200.computercraft.shared.computer.core.ServerComputer";
    private static final String OFF = Msg.of("players_disabled", "players are turned off on the server (players.enabled)");
    private static final String UNREADABLE = Msg.of("players_unreadable", "could not read the players on this server version");

    private final Object system; // the IComputerSystem
    private final BiConsumer<String, Object[]> events;
    private final boolean enabled;
    private final Tickets tickets; // one for the whole server
    private Map<String, String> online, using; // uuid -> name; null: not watching
    private int ticks;

    PlayersApi(Object system, BiConsumer<String, Object[]> events, boolean enabled, Tickets tickets) {
        this.system = system;
        this.events = events;
        this.enabled = enabled;
        this.tickets = tickets;
    }

    /** players.enabled in the config file; without the key, on */
    static boolean enabled(Path file) {
        if (!Files.exists(file)) return true;
        var p = new Properties();
        try (InputStream in = Files.newInputStream(file)) {
            p.load(in);
        } catch (IOException | IllegalArgumentException e) {
            return false;
        }
        return p.getProperty("players.enabled", "true").strip().equals("true");
    }

    @Override
    public String[] getNames() {
        return new String[] {"nexus_players"};
    }

    @LuaFunction(mainThread = true)
    public final Object[] list() {
        return answer(() -> online().stream().map(PlayersApi::person).toList());
    }

    @LuaFunction(mainThread = true)
    public final Object[] using() {
        return answer(() -> atScreen().stream().map(PlayersApi::person).toList());
    }

    @LuaFunction(mainThread = true)
    public final Object[] near(double radius) {
        if (enabled && !(radius > 0 && radius <= 32)) return new Object[] {null, Msg.of("players_radius", "radius between 0 and 32 blocks")};
        return answer(() -> {
            var world = call(system, "getLevel");
            var at = call(system, "getPosition");
            List<Map<String, Object>> out = new ArrayList<>();
            for (var player : online()) {
                if (call(player, "level") != world || (boolean) call(player, "isSpectator")) continue;
                double sum = 0;
                for (var axis : new String[] {"X", "Y", "Z"}) {
                    double d = ((Number) call(player, "get" + axis)).doubleValue() - ((Number) call(at, "get" + axis)).intValue() - 0.5;
                    sum += d * d;
                }
                if (Math.sqrt(sum) > radius) continue;
                var p = person(player);
                p.put("distance", (int) Math.sqrt(sum)); // whole blocks: fewer than triangulation would give
                out.add(p);
            }
            return out;
        });
    }

    /** ticket for the server computer to learn who is at this screen, when it is exactly one player */
    @LuaFunction(mainThread = true)
    public final Object[] ticket(int server, String challenge) {
        if (!enabled) return new Object[] {null, OFF};
        if (server < 0) return new Object[] {null, Msg.of("players_bad_server_id", "invalid server computer id")};
        if (challenge.length() > 64) return new Object[] {null, Msg.of("players_challenge_too_long", "challenge longer than 64 characters")};
        try {
            var users = atScreen();
            if (users.size() != 1) {
                return new Object[] {null, users.isEmpty() ? Msg.of("players_nobody", "nobody has this computer's screen open")
                        : Msg.of("players_more_than_one", "more than one player has this computer's screen open")};
            }
            var p = person(users.get(0));
            var token = tickets.issue(computerId(), server, (String) p.get("uuid"), (String) p.get("name"), challenge);
            return token == null ? new Object[] {null, Msg.of("ticket_limit", "too many pending tickets; wait a minute")} : new Object[] {token};
        } catch (ReflectiveOperationException | RuntimeException e) {
            return new Object[] {null, UNREADABLE};
        }
    }

    /** on the server computer: exchanges the ticket for who asked, once */
    @LuaFunction
    public final Object[] redeem(String token) {
        if (!enabled) return new Object[] {null, OFF};
        try {
            var t = tickets.redeem(token, computerId());
            // the same answer for missing, expired, used and another computer's ticket
            if (t == null) return new Object[] {null, Msg.of("ticket_invalid", "invalid or expired ticket")};
            return new Object[] {Map.of("uuid", t.uuid(), "name", t.name(), "from", t.client(), "challenge", t.challenge())};
        } catch (ReflectiveOperationException | RuntimeException e) {
            return new Object[] {null, UNREADABLE};
        }
    }

    private int computerId() throws ReflectiveOperationException {
        return (int) call(system, "getID");
    }

    /** turns on the nexus_player_join, _leave and _using events of this computer */
    @LuaFunction(mainThread = true)
    public final void watch() {
        if (!enabled) return;
        online = names(this::online);
        using = names(this::atScreen);
    }

    @Override
    public void update() {
        if (online == null || ++ticks % 10 != 0) return;
        var now = names(this::online);
        if (now != null) {
            now.forEach((id, name) -> {
                if (!online.containsKey(id)) event("nexus_player_join", id, name);
            });
            online.forEach((id, name) -> {
                if (!now.containsKey(id)) event("nexus_player_leave", id, name);
            });
            online = now;
        }
        var at = names(this::atScreen);
        if (at != null) {
            at.forEach((id, name) -> {
                if (using != null && !using.containsKey(id)) event("nexus_player_using", id, name);
            });
            using = at;
        }
    }

    private void event(String name, String uuid, String player) {
        events.accept(name, new Object[] {uuid, player});
    }

    private interface Read<T> {
        T get() throws ReflectiveOperationException;
    }

    private Object[] answer(Read<List<Map<String, Object>>> read) {
        if (!enabled) return new Object[] {null, OFF};
        try {
            return new Object[] {read.get()};
        } catch (ReflectiveOperationException | RuntimeException e) {
            return new Object[] {null, UNREADABLE};
        }
    }

    // for the events: uuid -> name, or null if the read failed
    private static Map<String, String> names(Read<List<Object>> read) {
        try {
            Map<String, String> out = new LinkedHashMap<>();
            for (var player : read.get()) {
                var p = person(player);
                out.put((String) p.get("uuid"), (String) p.get("name"));
            }
            return out;
        } catch (ReflectiveOperationException | RuntimeException e) {
            return null;
        }
    }

    @SuppressWarnings("unchecked")
    private List<Object> online() throws ReflectiveOperationException {
        var server = call(call(system, "getLevel"), "getServer");
        return (List<Object>) call(call(server, "getPlayerList"), "getPlayers");
    }

    private List<Object> atScreen() throws ReflectiveOperationException {
        var mine = serverComputer();
        List<Object> out = new ArrayList<>();
        for (var player : online()) {
            var menu = player.getClass().getField("containerMenu").get(player);
            if (implementsMenu(menu.getClass()) && call(menu, "getComputer") == mine) out.add(player);
        }
        return out;
    }

    private Object serverComputer() throws ReflectiveOperationException {
        for (var field : system.getClass().getDeclaredFields()) {
            if (field.getType().getName().equals(COMPUTER) && field.trySetAccessible()) {
                var value = field.get(system);
                if (value != null) return value;
            }
        }
        throw new NoSuchFieldException(COMPUTER);
    }

    private static boolean implementsMenu(Class<?> type) {
        if (type == null) return false;
        if (type.getName().equals(MENU)) return true;
        for (var i : type.getInterfaces()) if (implementsMenu(i)) return true;
        return implementsMenu(type.getSuperclass());
    }

    private static Object call(Object target, String name) throws ReflectiveOperationException {
        Method method = target.getClass().getMethod(name);
        method.trySetAccessible(); // public method of a non-public class
        return method.invoke(target);
    }

    private static Map<String, Object> person(Object player) {
        try {
            Map<String, Object> out = new LinkedHashMap<>();
            out.put("uuid", call(player, "getUUID").toString());
            out.put("name", call(call(player, "getGameProfile"), "getName"));
            return out;
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
    }
}
