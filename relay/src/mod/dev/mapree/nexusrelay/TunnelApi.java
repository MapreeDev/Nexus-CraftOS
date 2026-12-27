package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.IArguments;
import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaException;
import dan200.computercraft.api.lua.LuaFunction;

import java.nio.ByteBuffer;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.BiConsumer;
import java.util.function.IntSupplier;

/**
 * Global nexus_tunnel: id = request(caminho, corpo); a resposta chega no evento
 * nexus_tunnel_response(id, status, corpo). Os caminhos sao os de {@link Tunnels}.
 */
public final class TunnelApi implements ILuaAPI {
    private static final AtomicLong IDS = new AtomicLong();
    private final IntSupplier computer;
    private final BiConsumer<String, Object[]> events;
    private final Tunnels tunnels;
    private final AtomicInteger pending = new AtomicInteger();

    TunnelApi(IntSupplier computer, BiConsumer<String, Object[]> events, Tunnels tunnels) {
        this.computer = computer;
        this.events = events;
        this.tunnels = tunnels;
    }

    @Override
    public String[] getNames() {
        return new String[] {"nexus_tunnel"};
    }

    @LuaFunction
    public final long request(IArguments args) throws LuaException {
        return send(args.getString(0), args.optBytes(1).orElse(null));
    }

    long send(String target, ByteBuffer body) throws LuaException {
        if (pending.get() >= 32) throw new LuaException("pedidos demais");
        var bytes = new byte[body == null ? 0 : body.remaining()];
        if (body != null) body.duplicate().get(bytes);
        pending.incrementAndGet();
        long id = IDS.incrementAndGet();
        tunnels.handle(computer.getAsInt(), target, bytes).thenAccept(r -> {
            pending.decrementAndGet();
            events.accept("nexus_tunnel_response", new Object[] {id, r.status(), ByteBuffer.wrap(r.body())});
        });
        return id;
    }

    @Override
    public void shutdown() {
        tunnels.closeComputer(computer.getAsInt());
    }
}
