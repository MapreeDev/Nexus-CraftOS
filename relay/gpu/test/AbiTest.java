package dev.mapree.nexusrelay;

import java.nio.file.*;
import java.util.*;

/** Os deslocamentos que o Java calcula contra os do compilador C, para todas as structs. */
final class AbiTest {
    public static void main(String[] args) throws Exception {
        var include = Path.of(args[0]);
        var out = Path.of(args[1]);
        var abi = new Abi(Files.readString(include.resolve("webgpu/webgpu.h")), Files.readString(include.resolve("webgpu/wgpu.h")));
        var c = new StringBuilder("#include <stdio.h>\n#include <stddef.h>\n#include <webgpu/wgpu.h>\nint main(void){\n");
        var mine = new ArrayList<String>();
        for (var name : new TreeSet<>(abi.structNames())) {
            Abi.Struct s;
            try {
                s = abi.struct(name);
            } catch (IllegalStateException union) {
                continue; // com union (so em extensoes que nao usamos)
            }
            c.append("printf(\"").append(name).append(" %zu\\n\", sizeof(").append(name).append("));\n");
            mine.add(name + " " + s.size());
            for (var f : s.fields()) {
                c.append("printf(\"").append(name).append('.').append(f.name()).append(" %zu\\n\", offsetof(")
                        .append(name).append(", ").append(f.name()).append("));\n");
                mine.add(name + "." + f.name() + " " + f.offset());
            }
        }
        Files.writeString(out.resolve("abi.c"), c.append("return 0;}\n"));
        run("gcc", "-I" + include, "-o", out.resolve("abi").toString(), out.resolve("abi.c").toString());
        var theirs = run(out.resolve("abi").toString()).split("\n");
        check(mine.size() > 300, "poucas structs: " + mine.size());
        for (int i = 0; i < mine.size(); i++) check(mine.get(i).equals(theirs[i]), mine.get(i) + " (C: " + theirs[i] + ")");
        check(abi.value("WGPUTextureFormat", "depth24plus-stencil8") != null && abi.value("WGPUTextureViewDimension", "2d-array") != null
                && abi.value("WGPUBlendFactor", "one-minus-src-alpha") != null && abi.value("WGPUVertexFormat", "float32x3") != null, "enums");
        check(abi.value("WGPUBufferUsage", "Storage") == 0x80 && abi.value("WGPUInstanceBackend", "Vulkan") == 1, "bandeiras");
        System.out.println("abi OK (" + mine.size() + " deslocamentos)");
    }

    private static String run(String... command) throws Exception {
        var p = new ProcessBuilder(command).redirectErrorStream(true).start();
        var text = new String(p.getInputStream().readAllBytes());
        check(p.waitFor() == 0, text);
        return text;
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }
}
