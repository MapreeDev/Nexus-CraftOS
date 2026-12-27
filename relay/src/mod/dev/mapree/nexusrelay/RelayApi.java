package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.IComputerSystem;
import dan200.computercraft.api.lua.LuaException;
import dan200.computercraft.api.lua.LuaFunction;

import java.nio.ByteBuffer;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;

/** Global nexus_relay: id = request(caminho); a resposta chega no evento nexus_relay_response(id, status, corpo). */
public final class RelayApi implements ILuaAPI {
    private static final AtomicLong IDS = new AtomicLong();
    private final IComputerSystem computer;
    private final Child child;
    private final AtomicInteger pending = new AtomicInteger();

    RelayApi(IComputerSystem computer, Child child) {
        this.computer = computer;
        this.child = child;
    }

    @Override
    public String[] getNames() {
        return new String[] {"nexus_relay"};
    }

    @LuaFunction
    public final long request(String path) throws LuaException {
        if (path.length() > 4096 || !path.matches("/[!-~]*")) throw new LuaException("caminho inv\u00e1lido");
        if (pending.get() >= 8) throw new LuaException("pedidos demais");
        pending.incrementAndGet();
        long id = IDS.incrementAndGet();
        child.request(path).thenAccept(r -> {
            pending.decrementAndGet();
            computer.queueEvent("nexus_relay_response", id, r.status(), ByteBuffer.wrap(r.body()));
        });
        return id;
    }
}
