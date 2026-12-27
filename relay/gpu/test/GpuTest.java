package dev.mapree.nexusrelay;

import java.awt.image.BufferedImage;
import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import javax.imageio.ImageIO;

import dev.mapree.nexusrelay.Wire.Ref;

/** O processo da placa de verdade (precisa de Vulkan): java GpuTest nexus-gpu.jar */
final class GpuTest {
    private static final int CANVAS = 1;
    private static Process process;
    private static DataInputStream from;
    private static int seq;

    public static void main(String[] args) throws Exception {
        start(args[0]);
        var name = new String(send("/ok", new byte[0]).body(), StandardCharsets.UTF_8);
        check(!name.isEmpty(), "nome da placa");
        System.out.println("placa: " + name);
        triangle();
        compute();
        texture();
        errors();
        limits();
        timing();
        System.out.println("gpu OK");
        process.destroy();
    }

    static void start(String jar) throws Exception {
        process = new ProcessBuilder(Path.of(System.getProperty("java.home"), "bin", "java").toString(), "--enable-native-access=ALL-UNNAMED",
                "-Xmx256m", "-jar", jar, "64").redirectError(ProcessBuilder.Redirect.INHERIT).start();
        from = new DataInputStream(new BufferedInputStream(process.getInputStream()));
    }

    static Reply send(String path, byte[] body) throws Exception {
        var out = process.getOutputStream();
        out.write((++seq + " " + path + " " + body.length + "\n").getBytes(StandardCharsets.UTF_8));
        out.write(body);
        out.flush();
        var head = new StringBuilder();
        for (int c = from.read(); c != '\n'; c = from.read()) {
            check(c >= 0, "o processo morreu");
            head.append((char) c);
        }
        var h = head.toString().split(" ");
        check(Integer.parseInt(h[0]) == seq, "numero");
        return new Reply(Integer.parseInt(h[1]), from.readNBytes(Integer.parseInt(h[2])), "");
    }

    /** resposta de um /b: erros, leituras e o que sobrou (o quadro) */
    record Answer(List<?> errors, Map<Integer, byte[]> reads, byte[] frame) {}

    static Answer batch(String query, Object... commands) throws Exception {
        var r = send("/b?c=" + CANVAS + query, Wire.encode(List.of(commands)));
        check(r.status() == 200, r.status() + " " + new String(r.body(), StandardCharsets.UTF_8));
        var b = r.body();
        int n = (b[0] & 255) | (b[1] & 255) << 8 | (b[2] & 255) << 16 | (b[3] & 255) << 24;
        var head = (Map<?, ?>) Wire.decode(Arrays.copyOfRange(b, 4, 4 + n));
        var reads = new HashMap<Integer, byte[]>();
        for (var one : (List<?>) head.get("reads")) {
            var pair = (List<?>) one;
            reads.put(((Number) pair.get(0)).intValue(), (byte[]) pair.get(1));
        }
        return new Answer((List<?>) head.get("errors"), reads, Arrays.copyOfRange(b, 4 + n, b.length));
    }

    static List<Object> c(Object... items) {
        return Arrays.asList(items);
    }

    static Map<String, Object> m(Object... pairs) {
        var out = new LinkedHashMap<String, Object>();
        for (int i = 0; i < pairs.length; i += 2) out.put((String) pairs[i], pairs[i + 1]);
        return out;
    }

    /** um quadro inteiro (um tamanho): a cor do ponto de cima a esquerda de cada letra */
    static int[][] dots(byte[] frame, int w, int h) {
        check(frame[0] == 1, "o primeiro quadro traz a paleta");
        var palette = Arrays.copyOfRange(frame, 1, 49);
        int rows = frame[49] & 255, at = 50;
        var out = new int[h][w];
        for (int r = 0; r < rows; r++) {
            int y = frame[at] & 255, x = frame[at + 1] & 255, n = frame[at + 2] & 255;
            at += 3;
            for (int i = 0; i < n; i++) {
                int text = frame[at + i] & 255, fg = Character.digit(frame[at + n + i], 16), bg = Character.digit(frame[at + 2 * n + i], 16);
                int color = (text - 128 & 1) != 0 ? fg : bg;
                out[y][x + i] = (palette[color * 3] & 255) << 16 | (palette[color * 3 + 1] & 255) << 8 | palette[color * 3 + 2] & 255;
            }
            at += 3 * n;
        }
        check(at == frame.length, "sobrou quadro");
        return out;
    }

    static boolean near(int color, int want) {
        for (int i = 0; i < 24; i += 8) if (Math.abs((color >> i & 255) - (want >> i & 255)) > 40) return false;
        return true;
    }

    static final String FLAT = """
            @vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
              var p = array<vec2f, 3>(vec2f(0, 0.9), vec2f(-0.9, -0.9), vec2f(0.9, -0.9));
              return vec4f(p[i], 0, 1);
            }
            @fragment fn fs() -> @location(0) vec4f { return vec4f(1, 0, 0, 1); }
            """;

    static List<Object> pass(Object view, List<Object> ops) {
        return c("rp", m("colorAttachments", c(m("view", view, "loadOp", "clear", "storeOp", "store", "clearValue", c(0, 0, 1, 1)))), ops);
    }

    static void triangle() throws Exception {
        var a = batch("&s=20x10&f=1",
                c("canvas", CANVAS, 200, 150, "bgra8unorm"),
                c("shader", 2, FLAT),
                c("rpipe", 3, m("layout", "auto", "vertex", m("module", new Ref(2)),
                        "fragment", m("module", new Ref(2), "targets", c(m("format", "bgra8unorm"))))),
                c("view", 4, new Ref(CANVAS), null),
                c("submit", c(c(pass(new Ref(4), c(c("pipeline", new Ref(3)), c("draw", 3)))))));
        check(a.errors.isEmpty(), "erros: " + a.errors);
        var d = dots(a.frame, 20, 10);
        check(near(d[6][10], 0xFF0000), "o meio e vermelho: " + Integer.toHexString(d[6][10]));
        check(near(d[0][0], 0x0000FF), "o canto e azul: " + Integer.toHexString(d[0][0]));
        // o mesmo quadro de novo: nada mudou
        var same = batch("&s=20x10");
        check(same.frame.length == 2 && same.frame[0] == 0 && same.frame[1] == 0, "sem mudanca: " + same.frame.length);
    }

    static final String DOUBLE = """
            @group(0) @binding(0) var<storage, read_write> data: array<f32>;
            @compute @workgroup_size(64) fn main(@builtin(global_invocation_id) id: vec3u) {
              if (id.x < arrayLength(&data)) { data[id.x] = data[id.x] * 2.0; }
            }
            """;

    static void compute() throws Exception {
        var input = new byte[16];
        var floats = java.nio.ByteBuffer.wrap(input).order(java.nio.ByteOrder.LITTLE_ENDIAN);
        for (float f : new float[] {1, 2, 3, 4}) floats.putFloat(f);
        var a = batch("",
                c("buffer", 10, m("size", 16, "usage", 0x80 | 0x4), input), // STORAGE | COPY_SRC, mappedAtCreation
                c("buffer", 11, m("size", 16, "usage", 0x1 | 0x8)), // MAP_READ | COPY_DST
                c("shader", 12, DOUBLE),
                c("cpipe", 13, m("layout", "auto", "compute", m("module", new Ref(12), "entryPoint", "main"))),
                c("autolayout", 14, new Ref(13), 0),
                c("group", 15, m("layout", new Ref(14), "entries", c(m("binding", 0, "resource", m("buffer", new Ref(10)))))),
                c("submit", c(c(c("cp", c(c("pipeline", new Ref(13)), c("group", 0, new Ref(15)), c("dispatch", 1))),
                        c("b2b", new Ref(10), 0, new Ref(11), 0, 16)))),
                c("read", new Ref(11), 0, 16, 7));
        check(a.errors.isEmpty(), "erros: " + a.errors);
        var out = java.nio.ByteBuffer.wrap(a.reads.get(7)).order(java.nio.ByteOrder.LITTLE_ENDIAN);
        check(out.getFloat(0) == 2 && out.getFloat(12) == 8, "compute: " + out.getFloat(0) + " " + out.getFloat(12));
    }

    static void texture() throws Exception {
        var png = new BufferedImage(2, 2, BufferedImage.TYPE_INT_ARGB);
        for (int y = 0; y < 2; y++) for (int x = 0; x < 2; x++) png.setRGB(x, y, 0xFF00FF00);
        var file = new ByteArrayOutputStream();
        ImageIO.write(png, "png", file);
        var shader = """
                @group(0) @binding(0) var s: sampler;
                @group(0) @binding(1) var t: texture_2d<f32>;
                @vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f {
                  var p = array<vec2f, 3>(vec2f(-1, -1), vec2f(3, -1), vec2f(-1, 3));
                  return vec4f(p[i], 0, 1);
                }
                @fragment fn fs() -> @location(0) vec4f { return textureSample(t, s, vec2f(0.5, 0.5)); }
                """;
        var a = batch("&s=10x5&f=1",
                c("texture", 20, m("size", c(2, 2), "format", "rgba8unorm", "usage", 0x2 | 0x4 | 0x10)),
                c("image", m("texture", new Ref(20)), file.toByteArray(), false),
                c("sampler", 21, m("magFilter", "linear")),
                c("shader", 22, shader),
                c("rpipe", 23, m("vertex", m("module", new Ref(22)), "fragment", m("module", new Ref(22), "targets", c(m("format", "bgra8unorm"))))),
                c("autolayout", 24, new Ref(23), 0),
                c("view", 25, new Ref(20), null),
                c("group", 26, m("layout", new Ref(24), "entries", c(m("binding", 0, "resource", new Ref(21)), m("binding", 1, "resource", new Ref(25))))),
                c("submit", c(c(pass(new Ref(4), c(c("pipeline", new Ref(23)), c("group", 0, new Ref(26)), c("draw", 3)))))));
        check(a.errors.isEmpty(), "erros: " + a.errors);
        var d = dots(a.frame, 10, 5);
        check(near(d[2][5], 0x00FF00), "a textura e verde: " + Integer.toHexString(d[2][5]));
    }

    static void errors() throws Exception {
        var a = batch("", c("shader", 30, "isto nao e wgsl"));
        check(a.errors.size() >= 1 && a.errors.getFirst().toString().length() > 20, "erro de shader: " + a.errors);
        // o tipo do objeto e conferido: um buffer no lugar de um pipeline
        a = batch("", c("submit", c(c(pass(new Ref(4), c(c("pipeline", new Ref(10))))))));
        check(a.errors.toString().contains("objeto"), "tipo errado: " + a.errors);
        // o Lua manda o conteudo ausente como null
        a = batch("", c("buffer", 40, m("size", 16, "usage", 8), null));
        check(a.errors.isEmpty(), "buffer sem conteudo: " + a.errors);
        // an empty binding takes the WebGPU defaults; wgpu-native aborts the process on an undefined one
        a = batch("", c("bgl", 141, m("entries", c(m("binding", 0, "visibility", 2, "texture", m()),
                m("binding", 1, "visibility", 2, "sampler", m()), m("binding", 2, "visibility", 2, "buffer", m())))));
        check(a.errors.isEmpty(), "default bindings: " + a.errors);
        a = batch("", c("write", new Ref(999), 0, new byte[4]), c("lixo"), c("buffer"), c("buffer", 31, m("size", -1, "usage", 8)));
        check(a.errors.size() >= 3, "comandos ruins: " + a.errors);
        // validacao da placa (uso errado) volta como texto, e o processo continua
        a = batch("", c("buffer", 32, m("size", 16, "usage", 0x20)), c("write", new Ref(32), 0, new byte[4]));
        check(!a.errors.isEmpty(), "writeBuffer sem COPY_DST");
        a = batch("", c("submit", c(c(c("b2b", new Ref(10), 0, new Ref(10), 0, 16)))));
        check(!a.errors.isEmpty(), "copia para o mesmo buffer");
        check(send("/b", new byte[] {'a', 9, 0, 0, 0}).status() == 400, "corpo quebrado");
        check(send("/b?s=999x999", new byte[0]).status() == 400, "tamanho absurdo");
        check(send("/ok", new byte[0]).status() == 200, "segue vivo");
    }

    static void limits() throws Exception {
        var a = batch("", c("buffer", 40, m("size", 1 << 30, "usage", 8)));
        check(a.errors.toString().contains("grande"), "buffer de 1 GB: " + a.errors);
        a = batch("", c("texture", 41, m("size", c(4096, 4096, 16), "format", "rgba8unorm", "usage", 4)));
        check(a.errors.toString().contains("mem"), "teto de memoria: " + a.errors);
        a = batch("", c("canvas", 42, 4000, 4000, "rgba8unorm"));
        check(!a.errors.isEmpty(), "canvas enorme");
        a = batch("", c("submit", c(c(pass(new Ref(4), c(c("pipeline", new Ref(3)), c("draw", 1e9)))))));
        check(a.errors.toString().contains("grande"), "draw enorme: " + a.errors);
    }

    static void timing() throws Exception {
        batch("", c("canvas", CANVAS + 100, 640, 480, "bgra8unorm"));
        var view = c("view", 200, new Ref(101), null);
        var draw = c("submit", c(c(pass(new Ref(200), c(c("pipeline", new Ref(3)), c("draw", 3))))));
        var r = send("/b?c=101&s=104x52,39x19&f=1", Wire.encode(c(view, draw)));
        check(r.status() == 200, "quadro 640x480");
        long best = Long.MAX_VALUE, bytes = 0;
        for (int i = 0; i < 30; i++) {
            long t = System.nanoTime();
            r = send("/b?c=101&s=104x52,39x19&f=1", Wire.encode(c(draw)));
            best = Math.min(best, System.nanoTime() - t);
            bytes = r.body().length;
        }
        System.out.printf("640x480 -> 104x52 e 39x19 letras: %.1f ms por quadro, %d bytes%n", best / 1e6, bytes);
    }

    static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }
}
