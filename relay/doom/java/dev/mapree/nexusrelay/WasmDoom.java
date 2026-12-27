// SPDX-License-Identifier: GPL-3.0-or-later
package dev.mapree.nexusrelay;

import com.dylibso.chicory.compiler.MachineFactoryCompiler;
import com.dylibso.chicory.runtime.HostFunction;
import com.dylibso.chicory.runtime.Instance;
import com.dylibso.chicory.runtime.Store;
import com.dylibso.chicory.runtime.WasmFunctionHandle;
import com.dylibso.chicory.wasi.WasiExitException;
import com.dylibso.chicory.wasi.WasiOptions;
import com.dylibso.chicory.wasi.WasiPreview1;
import com.dylibso.chicory.wasm.Parser;
import com.dylibso.chicory.wasm.types.FunctionType;
import com.dylibso.chicory.wasm.types.ValType;

import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Collections;
import java.util.List;

/**
 * nexus-doom.jar: o Doom de verdade (doomgeneric compilado para WebAssembly, rodado pelo Chicory),
 * falando com o relay pela entrada e saida padrao.   java -jar nexus-doom.jar arquivo.wad
 */
public final class WasmDoom implements DoomGame {
    private final Path wad;

    private WasmDoom(Path wad) {
        this.wad = wad;
    }

    public static void main(String[] args) throws Exception {
        if (args.length != 1 || !Files.isRegularFile(Path.of(args[0]))) {
            System.err.println("uso: java -jar nexus-doom.jar arquivo.wad");
            System.exit(2);
        }
        DoomHost.serve(new WasmDoom(Path.of(args[0]).toAbsolutePath()));
        System.exit(0);
    }

    private static HostFunction host(String name, int params, boolean result, WasmFunctionHandle handle) {
        return new HostFunction("nexus", name, FunctionType.of(Collections.nCopies(params, ValType.I32),
                result ? List.of(ValType.I32) : List.of()), handle);
    }

    @Override
    public void run(Io io, Path home) throws Exception {
        var module = Parser.parse(WasmDoom.class.getResourceAsStream("/doom.wasm"));
        long start = System.nanoTime();
        var options = WasiOptions.builder().withStdout(System.err).withStderr(System.err)
                .withArguments(List.of("doom", "-iwad", "/wad/" + wad.getFileName()))
                .withDirectory(".", home).withDirectory("/wad", wad.getParent()).build();
        try (var wasi = WasiPreview1.builder().withOptions(options).build()) {
            var store = new Store().addFunction(wasi.toHostFunctions()).addFunction(
                    host("frame", 2, false, (i, a) -> {
                        io.frame(i.memory().readBytes((int) a[0], 320 * 200), i.memory().readBytes((int) a[1], 1024));
                        return null;
                    }),
                    host("ticks", 0, true, (i, a) -> new long[] {(System.nanoTime() - start) / 1_000_000}),
                    host("sleep", 1, false, (i, a) -> {
                        try {
                            Thread.sleep(Math.max(1, Math.min(1000, a[0])));
                        } catch (InterruptedException e) {
                            throw new IllegalStateException(e);
                        }
                        return null;
                    }),
                    host("music_data", 3, false, (i, a) -> {
                        var lump = i.memory().readBytes((int) a[1], (int) a[2]);
                        if (a[0] == 0) io.musicBank(lump);
                        else io.musicSong(lump);
                        return null;
                    }),
                    host("music", 2, false, (i, a) -> {
                        switch ((int) a[0]) {
                            case 0 -> io.musicStop();
                            case 1 -> io.musicPlay(a[1] != 0);
                            case 2 -> io.musicPause(a[1] != 0);
                            default -> io.musicVolume((int) a[1]);
                        }
                        return null;
                    }),
                    host("status", 2, false, (i, a) -> {
                        io.status(i.memory().readBytes((int) a[0], (int) a[1]));
                        return null;
                    }),
                    host("saved", 0, false, (i, a) -> {
                        io.saved();
                        return null;
                    }),
                    host("key", 0, true, (i, a) -> new long[] {io.key()}),
                    host("sound_start", 5, false, (i, a) -> {
                        io.soundStart((int) a[0], i.memory().readBytes((int) a[1], (int) a[2]), (int) a[3], (int) a[4]);
                        return null;
                    }),
                    host("sound_stop", 1, false, (i, a) -> {
                        io.soundStop((int) a[0]);
                        return null;
                    }),
                    host("sound_playing", 1, true, (i, a) -> new long[] {io.soundPlaying((int) a[0]) ? 1 : 0}),
                    host("sound_params", 3, false, (i, a) -> {
                        io.soundParams((int) a[0], (int) a[1], (int) a[2]);
                        return null;
                    }));
            Instance.builder(module).withImportValues(store.toImportValues())
                    .withMachineFactory(MachineFactoryCompiler.compile(module))
                    .build(); // _start roda aqui e so volta quando o jogo sai
        } catch (WasiExitException e) {
            if (e.exitCode() != 0) throw e;
        }
    }
}
