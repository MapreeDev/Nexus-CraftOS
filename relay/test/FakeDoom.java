package dev.mapree.nexusrelay;

import java.nio.file.*;
import java.util.*;

/**
 * Fake Doom for the tests, with the same host as the real one: left red and right blue;
 * with a key held the left turns green; 13 saves a game (left blue when there is one);
 * 163 (fire) plays a sound; 255 quits the game.
 */
public final class FakeDoom {
    public static void main(String[] args) throws Exception {
        if (Files.readString(Path.of(args[0])).startsWith("ruim")) System.exit(1);
        DoomHost.serve((io, home) -> {
            var save = home.resolve(".savegame/doomsav0.dsg");
            var held = new HashSet<Integer>();
            var palette = DoomTest.palette();
            while (true) {
                for (int k = io.key(); k >= 0; k = io.key()) {
                    int code = k & 255;
                    if (code == 255) return;
                    if (k >> 8 == 1 && code == 13) {
                        Files.writeString(Files.createDirectories(save.getParent()).resolve(save.getFileName()), "fase");
                        io.saved();
                    }
                    if (k >> 8 == 0) held.remove(code);
                    else if (held.add(code) && code == 163) io.soundStart(0, DoomTest.lump(5512), 127, 128);
                }
                io.status("75 20 40\n".getBytes());
                io.frame(DoomTest.screen(!held.isEmpty() ? DoomTest.GREEN : Files.exists(save) ? DoomTest.BLUE : DoomTest.RED, DoomTest.BLUE), palette);
                Thread.sleep(28);
            }
        });
        System.exit(0);
    }
}
