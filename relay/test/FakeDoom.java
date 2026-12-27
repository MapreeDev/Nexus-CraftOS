package dev.mapree.nexusrelay;

import java.nio.file.*;
import java.util.*;

/**
 * Doom de mentira para os testes, com o mesmo host do de verdade: esquerda vermelha e direita azul;
 * com tecla apertada a esquerda fica verde; 157 (atirar) toca um som; 255 sai do jogo.
 */
public final class FakeDoom {
    public static void main(String[] args) throws Exception {
        if (Files.readString(Path.of(args[0])).startsWith("ruim")) System.exit(1);
        DoomHost.serve(io -> {
            var held = new HashSet<Integer>();
            var palette = DoomTest.palette();
            while (true) {
                for (int k = io.key(); k >= 0; k = io.key()) {
                    int code = k & 255;
                    if (code == 255) return;
                    if (k >> 8 == 0) held.remove(code);
                    else if (held.add(code) && code == 157) io.soundStart(0, DoomTest.lump(5512), 127, 128);
                }
                io.frame(DoomTest.screen(held.isEmpty() ? DoomTest.RED : DoomTest.GREEN, DoomTest.BLUE), palette);
                Thread.sleep(28);
            }
        });
        System.exit(0);
    }
}
