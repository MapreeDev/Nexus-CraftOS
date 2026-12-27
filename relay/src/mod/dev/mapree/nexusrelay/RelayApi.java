package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.IArguments;
import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaException;
import dan200.computercraft.api.lua.LuaFunction;

import java.nio.ByteBuffer;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.BiConsumer;

/** Global nexus_relay: id = request(caminho[, corpo]); a resposta chega no evento nexus_relay_response(id, status, corpo). */
public final class RelayApi implements ILuaAPI {
    private static final AtomicLong IDS = new AtomicLong();
    private final BiConsumer<String, Object[]> events;
    private final Child child;
    private final AtomicInteger pending = new AtomicInteger();

    RelayApi(BiConsumer<String, Object[]> events, Child child) {
        this.events = events;
        this.child = child;
    }

    @Override
    public String[] getNames() {
        return new String[] {"nexus_relay"};
    }

    @LuaFunction
    public final long request(IArguments args) throws LuaException {
        return send(args.getString(0), args.optBytes(1).orElse(null));
    }

    // corpo: um pedaco de video do disco (ver Uploads)
    long send(String path, ByteBuffer body) throws LuaException {
        if (path.length() > 4096 || !path.matches("/[!-~]*")) throw new LuaException("caminho inv\u00e1lido");
        if (body != null && body.remaining() > 128 << 10) throw new LuaException("corpo grande demais");
        if (pending.get() >= 8) throw new LuaException("pedidos demais");
        var bytes = body == null ? null : new byte[body.remaining()];
        if (body != null) body.duplicate().get(bytes);
        pending.incrementAndGet();
        long id = IDS.incrementAndGet();
        child.request(path, bytes).thenAccept(r -> {
            pending.decrementAndGet();
            events.accept("nexus_relay_response", new Object[] {id, r.status(), ByteBuffer.wrap(r.body())});
        });
        return id;
    }
}
