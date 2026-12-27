package dev.mapree.nexusrelay;

import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.*;

/**
 * Os valores que vao e voltam entre o computador (src/nexus/gpu.lua) e o processo da placa. Um byte de
 * tipo e o conteudo; tamanhos em 4 bytes, little endian:
 * <pre>
 * n t f          nada, verdadeiro, falso
 * d texto \0     numero
 * s|b tam bytes  texto (String, UTF-8) ou bytes (byte[])
 * a n valores    lista
 * m n (tam1 nome valor)*   mapa
 * r id           um objeto criado antes ({@link Ref})
 * </pre>
 * O que chega vem da pagina: nada aqui confia em tamanho nem em profundidade.
 */
final class Wire {
    record Ref(int id) {}

    private static final int MAX_DEPTH = 16, MAX_VALUES = 500_000;

    private final byte[] in;
    private int at, values;

    private Wire(byte[] in) {
        this.in = in;
    }

    static Object decode(byte[] bytes) {
        var w = new Wire(bytes);
        var value = w.read(0);
        if (w.at != bytes.length) throw bad();
        return value;
    }

    private static IllegalArgumentException bad() {
        return new IllegalArgumentException("pedido inv\u00e1lido");
    }

    private int u8() {
        if (at >= in.length) throw bad();
        return in[at++] & 255;
    }

    private int u32() {
        int v = u8() | u8() << 8 | u8() << 16 | u8() << 24;
        if (v < 0) throw bad();
        return v;
    }

    private byte[] take(int n) {
        if (n > in.length - at) throw bad();
        var out = Arrays.copyOfRange(in, at, at + n);
        at += n;
        return out;
    }

    private Object read(int depth) {
        if (depth > MAX_DEPTH || ++values > MAX_VALUES) throw bad();
        switch (u8()) {
            case 'n':
                return null;
            case 't':
                return true;
            case 'f':
                return false;
            case 'd': {
                int from = at;
                while (u8() != 0) if (at - from > 40) throw bad();
                return Double.parseDouble(new String(in, from, at - 1 - from, StandardCharsets.US_ASCII));
            }
            case 's':
                return new String(take(u32()), StandardCharsets.UTF_8);
            case 'b':
                return take(u32());
            case 'r':
                return new Ref(u32());
            case 'a': {
                int n = u32();
                if (n > in.length - at) throw bad();
                var list = new ArrayList<>(n);
                for (int i = 0; i < n; i++) list.add(read(depth + 1));
                return list;
            }
            case 'm': {
                int n = u32();
                if (n > in.length - at) throw bad();
                var map = new LinkedHashMap<String, Object>();
                for (int i = 0; i < n; i++) {
                    var key = new String(take(u8()), StandardCharsets.UTF_8);
                    map.put(key, read(depth + 1));
                }
                return map;
            }
            default:
                throw bad();
        }
    }

    static byte[] encode(Object value) {
        var out = new ByteArrayOutputStream();
        write(out, value);
        return out.toByteArray();
    }

    private static void u32(ByteArrayOutputStream out, int v) {
        for (int i = 0; i < 32; i += 8) out.write(v >>> i);
    }

    private static void write(ByteArrayOutputStream out, Object value) {
        switch (value) {
            case null -> out.write('n');
            case Boolean b -> out.write(b ? 't' : 'f');
            case Number n -> {
                out.write('d');
                out.writeBytes(String.valueOf(n).getBytes(StandardCharsets.US_ASCII));
                out.write(0);
            }
            case String s -> {
                out.write('s');
                var bytes = s.getBytes(StandardCharsets.UTF_8);
                u32(out, bytes.length);
                out.writeBytes(bytes);
            }
            case byte[] b -> {
                out.write('b');
                u32(out, b.length);
                out.writeBytes(b);
            }
            case Ref r -> {
                out.write('r');
                u32(out, r.id);
            }
            case List<?> list -> {
                out.write('a');
                u32(out, list.size());
                list.forEach(v -> write(out, v));
            }
            case Map<?, ?> map -> {
                out.write('m');
                u32(out, map.size());
                map.forEach((k, v) -> {
                    var key = k.toString().getBytes(StandardCharsets.UTF_8);
                    out.write(key.length);
                    out.writeBytes(key);
                    write(out, v);
                });
            }
            default -> throw new IllegalStateException("tipo " + value.getClass());
        }
    }
}
