package dev.mapree.nexusrelay;

import dan200.computercraft.api.ComputerCraftAPI;
import net.neoforged.fml.ModContainer;
import net.neoforged.fml.common.Mod;

import java.nio.file.Path;

@Mod("nexusrelay")
public final class NexusRelayMod {
    public NexusRelayMod(ModContainer mod) {
        var child = new Child(mod.getModInfo().getOwningFile().getFile().getFilePath(),
                Path.of("nexus-relay-cache").toAbsolutePath());
        ComputerCraftAPI.registerAPIFactory(computer -> new RelayApi(computer::queueEvent, child));
        Runtime.getRuntime().addShutdownHook(new Thread(child::close));
        var tunnels = new Tunnels(TunnelConfig.load(TunnelConfig.FILE), System.out::println);
        ComputerCraftAPI.registerAPIFactory(computer -> ChannelApi.tunnel(computer::getID, computer::queueEvent, tunnels));
        Runtime.getRuntime().addShutdownHook(new Thread(tunnels::close));
        var doom = new Doom(DoomConfig.load(TunnelConfig.FILE), System.out::println);
        ComputerCraftAPI.registerAPIFactory(computer -> ChannelApi.doom(computer::getID, computer::queueEvent, doom));
        Runtime.getRuntime().addShutdownHook(new Thread(doom::close));
        var names = new Names(Path.of("nexus-relay-dns.txt"), System::currentTimeMillis);
        ComputerCraftAPI.registerAPIFactory(computer -> new DnsApi(computer::getID, names));
        var gpu = new Gpu(GpuConfig.load(TunnelConfig.FILE), System.out::println);
        ComputerCraftAPI.registerAPIFactory(computer -> ChannelApi.gpu(computer::getID, computer::queueEvent, gpu));
        Runtime.getRuntime().addShutdownHook(new Thread(gpu::close));
        boolean players = PlayersApi.enabled(TunnelConfig.FILE);
        var tickets = new Tickets(System::currentTimeMillis);
        ComputerCraftAPI.registerAPIFactory(computer -> new PlayersApi(computer, computer::queueEvent, players, tickets));
    }
}
