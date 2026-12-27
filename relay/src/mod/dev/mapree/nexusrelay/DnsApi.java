package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaFunction;

import java.util.function.IntSupplier;

/**
 * Global nexus_dns: the game network's DNS (see {@link Names}). The computer number comes from
 * the game itself, never from the program, so nobody registers under another name. Refusals come back
 * as nil, code, reason.
 */
public final class DnsApi implements ILuaAPI {
    private final IntSupplier computer;
    private final Names names; // one for the whole server

    DnsApi(IntSupplier computer, Names names) {
        this.computer = computer;
        this.names = names;
    }

    @Override
    public String[] getNames() {
        return new String[] {"nexus_dns"};
    }

    @LuaFunction
    public final Object[] register(String name, int port) {
        return done(names.register(computer.getAsInt(), name, port));
    }

    @LuaFunction
    public final Object[] unregister(String name) {
        return done(names.release(computer.getAsInt(), name, true));
    }

    /** the program exited: the name is still mine, it only goes offline */
    @LuaFunction
    public final Object[] down(String name) {
        return done(names.release(computer.getAsInt(), name, false));
    }

    @LuaFunction
    public final Object[] lookup(String name) {
        var found = names.lookup(name);
        return found == null ? done("ENOTFOUND") : new Object[] {found};
    }

    @LuaFunction
    public final Object[] list() {
        return new Object[] {names.list()};
    }

    @Override
    public void shutdown() {
        names.offline(computer.getAsInt());
    }

    private static Object[] done(String code) {
        if (code == null) return new Object[] {true};
        var why = switch (code) {
            case "EINVAL" -> Msg.of("dns_invalid", "name (a-z, 0-9 and -, up to 32; pcN and localhost are reserved) or port invalid");
            case "EEXIST" -> Msg.of("dns_owned", "the name already belongs to another computer");
            case "EACCES" -> Msg.of("dns_not_owner", "the name belongs to another computer");
            case "ENOSPC" -> Msg.of("dns_limit", "name limit reached");
            default -> Msg.of("dns_not_found", "the name does not exist");
        };
        return new Object[] {null, code, why};
    }
}
