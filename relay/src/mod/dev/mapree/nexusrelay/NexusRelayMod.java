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
        ComputerCraftAPI.registerAPIFactory(computer -> new RelayApi(computer, child));
        Runtime.getRuntime().addShutdownHook(new Thread(child::close));
        var tunnels = new Tunnels(TunnelConfig.load(TunnelConfig.FILE), System.out::println);
        ComputerCraftAPI.registerAPIFactory(computer -> new TunnelApi(computer::getID, computer::queueEvent, tunnels));
        Runtime.getRuntime().addShutdownHook(new Thread(tunnels::close));
        boolean players = PlayersApi.enabled(TunnelConfig.FILE);
        var tickets = new Tickets(System::currentTimeMillis);
        ComputerCraftAPI.registerAPIFactory(computer -> new PlayersApi(computer, computer::queueEvent, players, tickets));
    }
}
