package dev.mapree.nexusrelay;

import dan200.computercraft.api.lua.IArguments;
import dan200.computercraft.api.lua.ILuaAPI;
import dan200.computercraft.api.lua.LuaException;
import dan200.computercraft.api.lua.LuaFunction;

import java.nio.ByteBuffer;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicLong;
import java.util.function.BiConsumer;
import java.util.function.BiFunction;
import java.util.function.IntSupplier;

/**
 * A request channel without network, as a global (nexus_tunnel, nexus_doom, nexus_gpu): id = request(path, body);
 * the reply comes in the GLOBAL_response(id, status, body) event. The paths are those of {@link Tunnels}, {@link Doom} and {@link Gpu}.
 */
public final class ChannelApi implements ILuaAPI {
    private static final AtomicLong IDS = new AtomicLong();
    private final String global;
    private final BiConsumer<String, Object[]> events;
    private final BiFunction<String, byte[], CompletableFuture<Reply>> handle;
    private final Runnable off;
    private final AtomicInteger pending = new AtomicInteger();

    private ChannelApi(String global, BiConsumer<String, Object[]> events, BiFunction<String, byte[], CompletableFuture<Reply>> handle, Runnable off) {
        this.global = global;
        this.events = events;
        this.handle = handle;
        this.off = off;
    }

    static ChannelApi tunnel(IntSupplier computer, BiConsumer<String, Object[]> events, Tunnels tunnels) {
        return new ChannelApi("nexus_tunnel", events, (target, body) -> tunnels.handle(computer.getAsInt(), target, body),
                () -> tunnels.closeComputer(computer.getAsInt()));
    }

    static ChannelApi doom(IntSupplier computer, BiConsumer<String, Object[]> events, Doom doom) {
        return new ChannelApi("nexus_doom", events, (target, body) -> doom.handle(computer.getAsInt(), target),
                () -> doom.closeComputer(computer.getAsInt()));
    }

    static ChannelApi gpu(IntSupplier computer, BiConsumer<String, Object[]> events, Gpu gpu) {
        return new ChannelApi("nexus_gpu", events, (target, body) -> gpu.handle(computer.getAsInt(), target, body),
                () -> gpu.closeComputer(computer.getAsInt()));
    }

    @Override
    public String[] getNames() {
        return new String[] {global};
    }

    @LuaFunction
    public final long request(IArguments args) throws LuaException {
        return send(args.getString(0), args.optBytes(1).orElse(null));
    }

    long send(String target, ByteBuffer body) throws LuaException {
        if (pending.get() >= 32) throw new LuaException(Msg.of("too_many_requests", "too many requests"));
        var bytes = new byte[body == null ? 0 : body.remaining()];
        if (body != null) body.duplicate().get(bytes);
        pending.incrementAndGet();
        long id = IDS.incrementAndGet();
        handle.apply(target, bytes).thenAccept(r -> {
            pending.decrementAndGet();
            events.accept(global + "_response", new Object[] {id, r.status(), ByteBuffer.wrap(r.body())});
        });
        return id;
    }

    @Override
    public void shutdown() {
        off.run();
    }
}
