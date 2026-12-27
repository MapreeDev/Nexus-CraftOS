package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaFunction;

import java.util.function.IntSupplier;

/**
 * Global nexus_dns: o DNS da rede do jogo (ver {@link Names}). O numero do computador vem do
 * proprio jogo, nunca do programa, entao ninguem registra em nome de outro. As recusas voltam
 * como nil, codigo, motivo.
 */
public final class DnsApi implements ILuaAPI {
    private final IntSupplier computer;
    private final Names names; // um so para o servidor inteiro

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

    /** o programa saiu: o nome continua meu, so fica fora do ar */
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
            case "EINVAL" -> "nome (a-z, 0-9 e -, at\u00e9 32; pcN e localhost s\u00e3o reservados) ou porta inv\u00e1lidos";
            case "EEXIST" -> "o nome j\u00e1 \u00e9 de outro computador";
            case "EACCES" -> "o nome \u00e9 de outro computador";
            case "ENOSPC" -> "limite de nomes atingido";
            default -> "o nome n\u00e3o existe";
        };
        return new Object[] {null, code, why};
    }
}
