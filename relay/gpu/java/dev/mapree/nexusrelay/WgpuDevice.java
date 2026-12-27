package dev.mapree.nexusrelay;

import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.lang.foreign.Arena;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.ValueLayout;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import java.util.*;
import javax.imageio.ImageIO;

/**
 * A placa de um computador: um dispositivo WebGPU e os objetos dele. Os comandos vem da pagina, que e
 * hostil: todo objeto e procurado pelo numero e pelo tipo, e todo tamanho tem teto.
 */
final class WgpuDevice implements GpuBackend {
    private static final long UNDEFINED64 = -1;
    private static final int MAX_OBJECTS = 8192, MAX_SIDE = 4096, MAX_SHADER = 128 * 1024, MAX_SHADERS = 256, MAX_ERRORS = 8;
    private static final long MAX_BUFFER = 128L << 20, MAX_READ = 8L << 20, MAX_VERTICES = 16L << 20, MAX_GROUPS = 1L << 20;
    private static final int MAX_CANVAS = 1280 * 1024;
    /** bytes por ponto; os formatos que faltam sao recusados (comprimidos pedem extensao) */
    private static final Map<String, Integer> FORMATS = formats();

    private static Map<String, Integer> formats() {
        var m = new HashMap<String, Integer>();
        for (var f : "r8unorm r8snorm r8uint r8sint stencil8".split(" ")) m.put(f, 1);
        for (var f : "rg8unorm rg8snorm rg8uint rg8sint r16uint r16sint r16float depth16unorm r16unorm r16snorm".split(" ")) m.put(f, 2);
        for (var f : ("rgba8unorm rgba8unorm-srgb rgba8snorm rgba8uint rgba8sint bgra8unorm bgra8unorm-srgb rg16uint rg16sint rg16float "
                + "r32uint r32sint r32float rgb10a2unorm rgb10a2uint rg11b10ufloat rgb9e5ufloat depth24plus depth32float "
                + "depth24plus-stencil8").split(" ")) m.put(f, 4);
        for (var f : "rg32uint rg32sint rg32float rgba16uint rgba16sint rgba16float depth32float-stencil8".split(" ")) m.put(f, 8);
        for (var f : "rgba32uint rgba32sint rgba32float".split(" ")) m.put(f, 16);
        return m;
    }

    private static final class Res {
        final String type;
        MemorySegment pointer;
        long bytes;
        // textura
        int width, height;
        String format;
        // de onde veio (vistas de uma textura que morreu morrem junto)
        int parent;

        Res(String type, MemorySegment pointer) {
            this.type = type;
            this.pointer = pointer;
        }
    }

    private final Abi abi;
    private final long memoryLimit;
    private final Map<Integer, Res> objects = new HashMap<>();
    private final List<String> errors = new ArrayList<>();
    private final Map<String, MemorySegment> stubs = new HashMap<>();
    private final MemorySegment instance, adapter, device, queue;
    private final String name;
    private long memory, vertices, groups;
    private int shaders;
    private String lost;

    // respostas dos callbacks
    private MemorySegment received;
    private int status;
    private String message;
    private Integer mapped;
    private String scoped;

    // leitura do quadro
    private MemorySegment readback;
    private long readbackSize;

    /** carrega o wgpu-native e abre a placa (Vulkan) */
    WgpuDevice(Path library, Abi abi, long memoryLimit) {
        this.abi = abi;
        this.memoryLimit = memoryLimit;
        abi.load(library);
        try (var arena = Arena.ofConfined()) {
            var m = marshal(arena);
            // so o Vulkan. WGPUInstanceExtras acaba numa union: de la so interessam o sType (8) e backends (16),
            // o resto vai zerado (por isso o tamanho com folga)
            var extras = arena.allocate(512, 8);
            extras.set(ValueLayout.JAVA_INT, 8, abi.value("WGPUNativeSType", "InstanceExtras").intValue());
            extras.set(ValueLayout.JAVA_LONG, 16, abi.value("WGPUInstanceBackend", "Vulkan"));
            var descriptor = m.build("WGPUInstanceDescriptor", null);
            descriptor.set(ValueLayout.ADDRESS, 0, extras);
            instance = (MemorySegment) abi.call("wgpuCreateInstance", descriptor);

            var options = m.build("WGPURequestAdapterOptions", Map.of("powerPreference", "high-performance", "backendType", "vulkan"));
            abi.call("wgpuInstanceRequestAdapter", instance, options,
                    info(arena, "WGPURequestAdapterCallbackInfo", "onHandle", "i", "p", "WGPUStringView", "p", "p"));
            adapter = await("a placa");

            var deviceDescriptor = m.build("WGPUDeviceDescriptor", null);
            var d = abi.struct("WGPUDeviceDescriptor");
            var lostInfo = info(arena, "WGPUDeviceLostCallbackInfo", "onLost", "p", "i", "WGPUStringView", "p", "p");
            MemorySegment.copy(lostInfo, 0, deviceDescriptor, d.field("deviceLostCallbackInfo").offset(), lostInfo.byteSize());
            var error = d.field("uncapturedErrorCallbackInfo");
            deviceDescriptor.set(ValueLayout.ADDRESS, error.offset() + abi.struct(error.type()).field("callback").offset(),
                    abi.callback(this, "onError", "p", "i", "WGPUStringView", "p", "p"));
            abi.call("wgpuAdapterRequestDevice", adapter, deviceDescriptor,
                    info(arena, "WGPURequestDeviceCallbackInfo", "onHandle", "i", "p", "WGPUStringView", "p", "p"));
            device = await("o dispositivo");
            queue = (MemorySegment) abi.call("wgpuDeviceGetQueue", device);

            var adapterInfo = m.build("WGPUAdapterInfo", null);
            abi.call("wgpuAdapterGetInfo", adapter, adapterInfo);
            var i = abi.struct("WGPUAdapterInfo");
            name = text(adapterInfo.asSlice(i.field("device").offset(), 16));
        }
    }

    @Override
    public String name() {
        return name;
    }

    private MemorySegment info(Arena arena, String struct, String method, String... arguments) {
        var s = abi.struct(struct);
        var out = arena.allocate(s.layout());
        out.set(ValueLayout.JAVA_INT, s.field("mode").offset(), abi.value("WGPUCallbackMode", "AllowProcessEvents").intValue());
        out.set(ValueLayout.ADDRESS, s.field("callback").offset(),
                stubs.computeIfAbsent(method, k -> abi.callback(this, method, arguments)));
        return out;
    }

    private MemorySegment await(String what) {
        for (int i = 0; received == null && i < 1000; i++) {
            abi.call("wgpuInstanceProcessEvents", instance);
        }
        if (received == null || status != 1 || received.address() == 0) {
            throw new IllegalStateException("n\u00e3o abri " + what + ": " + message);
        }
        var out = received;
        received = null;
        return out;
    }

    private static String text(MemorySegment view) {
        var data = view.get(ValueLayout.ADDRESS, 0);
        long n = view.get(ValueLayout.JAVA_LONG, 8);
        if (data.address() == 0 || n == 0) return "";
        data = data.reinterpret(n < 0 ? 8192 : Math.min(n, 8192));
        if (n < 0) return data.getString(0);
        return new String(data.toArray(ValueLayout.JAVA_BYTE), StandardCharsets.UTF_8);
    }

    // ---- callbacks (chamados pelo wgpu dentro das chamadas acima) ----

    void onHandle(int status, MemorySegment handle, MemorySegment message, MemorySegment a, MemorySegment b) {
        this.status = status;
        this.received = handle;
        this.message = text(message);
    }

    void onError(MemorySegment device, int type, MemorySegment message, MemorySegment a, MemorySegment b) {
        report(text(message));
    }

    void onLost(MemorySegment device, int reason, MemorySegment message, MemorySegment a, MemorySegment b) {
        if (reason != 2) lost = "a placa perdeu o dispositivo: " + text(message); // 2: fomos nos (Destroyed)
    }

    void onScope(int status, int type, MemorySegment message, MemorySegment a, MemorySegment b) {
        if (type != 1) scoped = text(message); // 1: nenhum erro
    }

    void onMap(int status, MemorySegment message, MemorySegment a, MemorySegment b) {
        this.mapped = status;
        this.message = text(message);
    }

    private void report(String what) {
        if (errors.size() < MAX_ERRORS) errors.add(what.substring(0, Math.min(2000, what.length())));
    }

    // ---- objetos ----

    private Marshal marshal(Arena arena) {
        return new Marshal(abi, arena, (type, ref) -> get(ref.id(), type).pointer);
    }

    private Res get(Object ref, String type) {
        var r = ref instanceof Wire.Ref w ? objects.get(w.id()) : ref instanceof Number n ? objects.get(n.intValue()) : null;
        if (r == null || !r.type.equals(type)) throw new IllegalArgumentException("objeto inv\u00e1lido: " + type.substring(4));
        return r;
    }

    private Res add(Object id, String type, MemorySegment pointer, long bytes) {
        if (pointer.address() == 0) throw new IllegalArgumentException("a placa recusou " + type.substring(4));
        var r = new Res(type, pointer);
        r.bytes = bytes;
        memory += bytes;
        objects.put((int) number(id, 0, Integer.MAX_VALUE), r);
        return r;
    }

    private void room(Object id, long bytes) {
        if (objects.containsKey((int) number(id, 0, Integer.MAX_VALUE))) throw new IllegalArgumentException("n\u00famero repetido");
        if (objects.size() >= MAX_OBJECTS) throw new IllegalArgumentException("objetos demais na placa");
        if (bytes > memoryLimit - memory) {
            throw new IllegalArgumentException("sem mem\u00f3ria de placa (limite de " + (memoryLimit >> 20) + " MB)");
        }
    }

    private void destroy(int id) {
        var r = objects.remove(id);
        if (r == null) return;
        memory -= r.bytes;
        var kind = r.type.substring(4);
        if (kind.equals("Buffer") || kind.equals("Texture")) {
            abi.call("wgpu" + kind + "Destroy", r.pointer);
            for (var e : List.copyOf(objects.entrySet())) if (e.getValue().parent == id) destroy(e.getKey());
        }
        abi.call("wgpu" + kind + "Release", r.pointer);
    }

    private static double number(Object o, double from, double to) {
        if (o instanceof Number n && n.doubleValue() >= from && n.doubleValue() <= to) return n.doubleValue();
        throw new IllegalArgumentException("n\u00famero inv\u00e1lido: " + o);
    }

    private static long whole(Object o) {
        return (long) number(o, 0, 0x1p52);
    }

    private static Map<String, Object> map(Object o) {
        if (!(o instanceof Map<?, ?> m)) throw Marshal.invalid("esperava um objeto");
        var out = new HashMap<String, Object>();
        m.forEach((k, v) -> out.put((String) k, v));
        return out;
    }

    private static List<?> list(Object o) {
        if (o instanceof List<?> l) return l;
        if (o instanceof Map<?, ?> m && m.isEmpty()) return List.of();
        throw Marshal.invalid("esperava uma lista");
    }

    private static byte[] bytes(Object o) {
        if (o instanceof byte[] b) return b;
        throw Marshal.invalid("esperava bytes");
    }

    // ---- comandos ----

    @Override
    public List<String> run(List<?> commands, Map<Integer, byte[]> reads) {
        errors.clear();
        vertices = groups = 0;
        long read = 0;
        for (var one : commands) {
            try (var arena = Arena.ofConfined()) {
                var c = list(one);
                if (lost != null) break;
                if (c.get(0).equals("read")) {
                    var buffer = get(c.get(1), "WGPUBuffer");
                    long offset = whole(c.get(2)), size = whole(c.get(3));
                    if ((read += size) > MAX_READ || offset + size > buffer.bytes) throw new IllegalArgumentException("leitura grande demais");
                    reads.put((int) whole(c.get(4)), map(buffer.pointer, offset, size, arena));
                } else {
                    command((String) c.get(0), c, arena);
                }
            } catch (IllegalArgumentException | ClassCastException | IndexOutOfBoundsException e) {
                report(String.valueOf(e.getMessage()));
            }
        }
        abi.call("wgpuDevicePoll", device, false, null);
        if (lost != null) throw new IllegalStateException(lost);
        return List.copyOf(errors);
    }

    private void command(String name, List<?> c, Arena arena) {
        var m = marshal(arena);
        switch (name) {
            case "buffer" -> {
                var d = map(c.get(2));
                long size = whole(d.get("size"));
                if (size > MAX_BUFFER) throw new IllegalArgumentException("buffer grande demais (" + (MAX_BUFFER >> 20) + " MB)");
                room(c.get(1), size);
                var data = c.size() > 3 && c.get(3) != null ? bytes(c.get(3)) : null;
                d.put("mappedAtCreation", data != null);
                if (data != null && (data.length > size || size % 4 != 0)) throw Marshal.invalid("mappedAtCreation");
                var pointer = (MemorySegment) abi.call("wgpuDeviceCreateBuffer", device, m.build("WGPUBufferDescriptor", d));
                var r = add(c.get(1), "WGPUBuffer", pointer, size);
                if (data != null) {
                    var range = (MemorySegment) abi.call("wgpuBufferGetMappedRange", r.pointer, 0, size);
                    if (range.address() != 0) MemorySegment.copy(data, 0, range.reinterpret(size), ValueLayout.JAVA_BYTE, 0, data.length);
                    abi.call("wgpuBufferUnmap", r.pointer);
                }
            }
            case "texture" -> texture(c.get(1), map(c.get(2)), m);
            case "canvas" -> {
                int w = (int) number(c.get(2), 1, 2048), h = (int) number(c.get(3), 1, 2048);
                if ((long) w * h > MAX_CANVAS) throw new IllegalArgumentException("canvas grande demais");
                var format = (String) c.get(4);
                if (!format.matches("(rgba|bgra)8unorm(-srgb)?")) throw new IllegalArgumentException("formato de canvas: " + format);
                // RENDER_ATTACHMENT e COPY_SRC sempre; o resto a pagina pede
                long usage = 0x10 | 0x1 | (c.size() > 5 ? whole(c.get(5)) : 0);
                texture(c.get(1), new HashMap<>(Map.of("size", List.of(w, h), "format", format, "usage", usage)), m);
            }
            case "view" -> {
                var texture = get(c.get(2), "WGPUTexture");
                room(c.get(1), 0);
                var d = c.get(3) == null ? null : m.build("WGPUTextureViewDescriptor", c.get(3));
                add(c.get(1), "WGPUTextureView", (MemorySegment) abi.call("wgpuTextureCreateView", texture.pointer, d), 0).parent =
                        ((Wire.Ref) c.get(2)).id();
            }
            case "sampler" -> create(c, "Sampler", "WGPUSamplerDescriptor", m);
            case "bgl" -> create(c, "BindGroupLayout", "WGPUBindGroupLayoutDescriptor", m);
            case "pll" -> create(c, "PipelineLayout", "WGPUPipelineLayoutDescriptor", m);
            case "rpipe" -> create(c, "RenderPipeline", "WGPURenderPipelineDescriptor", m);
            case "cpipe" -> create(c, "ComputePipeline", "WGPUComputePipelineDescriptor", m);
            case "shader" -> {
                var code = (String) c.get(2);
                if (code.length() > MAX_SHADER || ++shaders > MAX_SHADERS) throw new IllegalArgumentException("shaders demais ou grande demais");
                room(c.get(1), 0);
                var source = m.build("WGPUShaderSourceWGSL", null);
                var s = abi.struct("WGPUShaderSourceWGSL");
                source.set(ValueLayout.JAVA_INT, 8, abi.value("WGPUSType", "ShaderSourceWGSL").intValue());
                MemorySegment.copy(m.string(code), 0, source, s.field("code").offset(), 16);
                var d = m.build("WGPUShaderModuleDescriptor", null);
                d.set(ValueLayout.ADDRESS, 0, source);
                add(c.get(1), "WGPUShaderModule", (MemorySegment) abi.call("wgpuDeviceCreateShaderModule", device, d), 0);
            }
            case "autolayout" -> {
                var pipeline = objects.get(((Wire.Ref) c.get(2)).id());
                if (pipeline == null || !pipeline.type.endsWith("Pipeline")) throw new IllegalArgumentException("pipeline inv\u00e1lido");
                room(c.get(1), 0);
                add(c.get(1), "WGPUBindGroupLayout", (MemorySegment) abi.call("wgpu" + pipeline.type.substring(4) + "GetBindGroupLayout",
                        pipeline.pointer, (int) number(c.get(3), 0, 3)), 0);
            }
            case "group" -> {
                var d = map(c.get(2));
                d.put("entries", list(d.get("entries")).stream().map(this::entry).toList());
                room(c.get(1), 0);
                add(c.get(1), "WGPUBindGroup", (MemorySegment) abi.call("wgpuDeviceCreateBindGroup", device,
                        m.build("WGPUBindGroupDescriptor", d)), 0);
            }
            case "destroy" -> destroy(((Wire.Ref) c.get(1)).id());
            case "write" -> {
                var buffer = get(c.get(1), "WGPUBuffer");
                long offset = whole(c.get(2));
                var data = bytes(c.get(3));
                if (offset % 4 != 0 || data.length % 4 != 0 || offset + data.length > buffer.bytes) throw Marshal.invalid("writeBuffer");
                if (data.length > 0) {
                    abi.call("wgpuQueueWriteBuffer", queue, buffer.pointer, offset, arena.allocateFrom(ValueLayout.JAVA_BYTE, data), data.length);
                }
            }
            case "writetex" -> writeTexture(c.get(1), bytes(c.get(2)), c.get(3), c.get(4), m, arena);
            case "image" -> image(c.get(1), bytes(c.get(2)), Boolean.TRUE.equals(c.get(3)), m, arena);
            case "submit" -> submit(list(c.get(1)), arena);
            default -> throw new IllegalArgumentException("comando desconhecido");
        }
    }

    private void create(List<?> c, String kind, String descriptor, Marshal m) {
        room(c.get(1), 0);
        var d = m.build(descriptor, c.get(2));
        add(c.get(1), "WGPU" + kind, (MemorySegment) abi.call("wgpuDeviceCreate" + kind, device, d), 0);
    }

    private void texture(Object id, Map<String, Object> d, Marshal m) {
        var size = d.get("size") instanceof List<?> l ? l : d.get("size") instanceof Map<?, ?> s
                ? Arrays.asList(s.get("width"), s.get("height"), s.get("depthOrArrayLayers")) : List.of();
        long w = size.size() > 0 ? whole(size.get(0)) : 0;
        long h = size.size() > 1 && size.get(1) != null ? whole(size.get(1)) : 1;
        long layers = size.size() > 2 && size.get(2) != null ? whole(size.get(2)) : 1;
        var format = String.valueOf(d.get("format"));
        var bpp = FORMATS.get(format);
        if (bpp == null) throw new IllegalArgumentException("formato de textura sem suporte: " + format);
        long samples = d.get("sampleCount") == null ? 1 : whole(d.get("sampleCount"));
        long mips = d.get("mipLevelCount") == null ? 1 : whole(d.get("mipLevelCount"));
        if (w < 1 || h < 1 || layers < 1 || w > MAX_SIDE || h > MAX_SIDE || layers > 256 || mips > 13 || samples != 1 && samples != 4) {
            throw new IllegalArgumentException("textura grande demais");
        }
        long total = w * h * layers * samples * bpp;
        if (mips > 1) total = total * 4 / 3;
        room(id, total);
        var pointer = (MemorySegment) abi.call("wgpuDeviceCreateTexture", device, m.build("WGPUTextureDescriptor", d));
        var r = add(id, "WGPUTexture", pointer, total);
        r.width = (int) w;
        r.height = (int) h;
        r.format = format;
    }

    private Map<String, Object> entry(Object o) {
        var e = map(o);
        var resource = e.remove("resource");
        if (resource instanceof Wire.Ref ref) {
            var r = objects.get(ref.id());
            var field = r == null ? null : switch (r.type) {
                case "WGPUSampler" -> "sampler";
                case "WGPUTextureView" -> "textureView";
                case "WGPUBuffer" -> "buffer";
                default -> null;
            };
            if (field == null) throw new IllegalArgumentException("recurso inv\u00e1lido no grupo");
            e.put(field, ref);
        } else {
            var b = map(resource);
            e.put("buffer", b.get("buffer"));
            e.put("offset", b.get("offset"));
            e.put("size", b.get("size"));
        }
        return e;
    }

    private void writeTexture(Object destination, byte[] data, Object layout, Object size, Marshal m, Arena arena) {
        abi.call("wgpuQueueWriteTexture", queue, m.build("WGPUTexelCopyTextureInfo", destination),
                arena.allocateFrom(ValueLayout.JAVA_BYTE, data), data.length, m.build("WGPUTexelCopyBufferLayout", layout),
                m.build("WGPUExtent3D", size));
    }

    /** copyExternalImageToTexture: a imagem (PNG, JPEG, GIF) e aberta aqui */
    private void image(Object destination, byte[] file, boolean flip, Marshal m, Arena arena) {
        var texture = get(map(destination).get("texture"), "WGPUTexture");
        try (var in = ImageIO.createImageInputStream(new ByteArrayInputStream(file))) {
            var readers = ImageIO.getImageReaders(in);
            if (!readers.hasNext()) throw new IllegalArgumentException("imagem desconhecida");
            var reader = readers.next();
            reader.setInput(in);
            int w = reader.getWidth(0), h = reader.getHeight(0);
            if (w > texture.width || h > texture.height) throw new IllegalArgumentException("imagem maior que a textura");
            BufferedImage image = reader.read(0);
            var rgb = image.getRGB(0, 0, w, h, null, 0, w);
            boolean bgra = texture.format.startsWith("bgra");
            var data = new byte[w * h * 4];
            for (int y = 0; y < h; y++) {
                for (int x = 0; x < w; x++) {
                    int p = rgb[(flip ? h - 1 - y : y) * w + x], at = (y * w + x) * 4;
                    data[at] = (byte) (p >> (bgra ? 0 : 16));
                    data[at + 1] = (byte) (p >> 8);
                    data[at + 2] = (byte) (p >> (bgra ? 16 : 0));
                    data[at + 3] = (byte) (p >>> 24);
                }
            }
            writeTexture(destination, data, Map.of("bytesPerRow", w * 4, "rowsPerImage", h), List.of(w, h), m, arena);
        } catch (IOException e) {
            throw new IllegalArgumentException("imagem com defeito: " + e.getMessage());
        }
    }

    private void submit(List<?> buffers, Arena arena) {
        if (buffers.size() > 256) throw new IllegalArgumentException("comandos demais");
        var finished = arena.allocate(ValueLayout.ADDRESS, Math.max(1, buffers.size()));
        int n = 0;
        for (var ops : buffers) {
            var encoder = (MemorySegment) abi.call("wgpuDeviceCreateCommandEncoder", device, null);
            try {
                for (var op : list(ops)) encode(encoder, list(op), arena);
                var buffer = finish(encoder, arena);
                if (buffer != null) finished.setAtIndex(ValueLayout.ADDRESS, n++, buffer);
            } finally {
                abi.call("wgpuCommandEncoderRelease", encoder);
            }
        }
        if (n > 0) abi.call("wgpuQueueSubmit", queue, n, finished);
        for (int i = 0; i < n; i++) abi.call("wgpuCommandBufferRelease", finished.getAtIndex(ValueLayout.ADDRESS, i));
    }

    /**
     * null: os comandos tinham erro (ja anotado). Entregar um buffer invalido ao wgpuQueueSubmit derruba o
     * processo, entao o erro e apanhado aqui.
     */
    private MemorySegment finish(MemorySegment encoder, Arena arena) {
        abi.call("wgpuDevicePushErrorScope", device, abi.value("WGPUErrorFilter", "Validation"));
        var buffer = (MemorySegment) abi.call("wgpuCommandEncoderFinish", encoder, null);
        scoped = null;
        abi.call("wgpuDevicePopErrorScope", device, info(arena, "WGPUPopErrorScopeCallbackInfo", "onScope", "i", "i", "WGPUStringView", "p", "p"));
        abi.call("wgpuInstanceProcessEvents", instance);
        if (scoped == null) return buffer;
        report(scoped);
        abi.call("wgpuCommandBufferRelease", buffer);
        return null;
    }

    private void encode(MemorySegment encoder, List<?> o, Arena arena) {
        var m = marshal(arena);
        var name = (String) o.get(0);
        switch (name) {
            case "rp" -> {
                var pass = (MemorySegment) abi.call("wgpuCommandEncoderBeginRenderPass", encoder, m.build("WGPURenderPassDescriptor", o.get(1)));
                try {
                    for (var op : list(o.get(2))) render(pass, list(op), arena);
                } finally {
                    abi.call("wgpuRenderPassEncoderEnd", pass);
                    abi.call("wgpuRenderPassEncoderRelease", pass);
                }
            }
            case "cp" -> {
                var pass = (MemorySegment) abi.call("wgpuCommandEncoderBeginComputePass", encoder, null);
                try {
                    for (var op : list(o.get(1))) compute(pass, list(op), arena);
                } finally {
                    abi.call("wgpuComputePassEncoderEnd", pass);
                    abi.call("wgpuComputePassEncoderRelease", pass);
                }
            }
            case "b2b" -> abi.call("wgpuCommandEncoderCopyBufferToBuffer", encoder, get(o.get(1), "WGPUBuffer").pointer, whole(o.get(2)),
                    get(o.get(3), "WGPUBuffer").pointer, whole(o.get(4)), whole(o.get(5)));
            case "b2t", "t2b" -> {
                boolean in = name.equals("b2t");
                var b = map(o.get(in ? 1 : 2));
                var buffer = m.build("WGPUTexelCopyBufferInfo", Map.of("layout", b, "buffer", b.get("buffer")));
                var texture = m.build("WGPUTexelCopyTextureInfo", o.get(in ? 2 : 1));
                abi.call("wgpuCommandEncoderCopy" + (in ? "BufferToTexture" : "TextureToBuffer"), encoder, in ? buffer : texture,
                        in ? texture : buffer, m.build("WGPUExtent3D", o.get(3)));
            }
            case "t2t" -> abi.call("wgpuCommandEncoderCopyTextureToTexture", encoder, m.build("WGPUTexelCopyTextureInfo", o.get(1)),
                    m.build("WGPUTexelCopyTextureInfo", o.get(2)), m.build("WGPUExtent3D", o.get(3)));
            case "clear" -> abi.call("wgpuCommandEncoderClearBuffer", encoder, get(o.get(1), "WGPUBuffer").pointer, whole(o.get(2)),
                    o.get(3) == null ? UNDEFINED64 : whole(o.get(3)));
            default -> throw new IllegalArgumentException("comando desconhecido");
        }
    }

    private void bindGroup(String kind, MemorySegment pass, List<?> o, Arena arena) {
        var offsets = o.size() > 3 && o.get(3) != null ? list(o.get(3)) : List.of();
        if (offsets.size() > 16) throw new IllegalArgumentException("deslocamentos demais");
        var at = arena.allocate(ValueLayout.JAVA_INT, Math.max(1, offsets.size()));
        for (int i = 0; i < offsets.size(); i++) at.setAtIndex(ValueLayout.JAVA_INT, i, (int) whole(offsets.get(i)));
        abi.call("wgpu" + kind + "SetBindGroup", pass, (int) number(o.get(1), 0, 7), get(o.get(2), "WGPUBindGroup").pointer,
                offsets.size(), at);
    }

    private void count(long n) {
        if ((vertices += n) > MAX_VERTICES * 4 || n > MAX_VERTICES) throw new IllegalArgumentException("desenho grande demais");
    }

    private static int u32(List<?> o, int i, long fallback) {
        return (int) (i < o.size() && o.get(i) != null ? (long) number(o.get(i), 0, 0xFFFFFFFFL) : fallback);
    }

    private void render(MemorySegment pass, List<?> o, Arena arena) {
        var p = "wgpuRenderPassEncoder";
        switch ((String) o.get(0)) {
            case "pipeline" -> abi.call(p + "SetPipeline", pass, get(o.get(1), "WGPURenderPipeline").pointer);
            case "group" -> bindGroup("RenderPassEncoder", pass, o, arena);
            case "vbuf" -> abi.call(p + "SetVertexBuffer", pass, u32(o, 1, 0), get(o.get(2), "WGPUBuffer").pointer,
                    o.get(3) == null ? 0 : whole(o.get(3)), o.get(4) == null ? UNDEFINED64 : whole(o.get(4)));
            case "ibuf" -> abi.call(p + "SetIndexBuffer", pass, get(o.get(1), "WGPUBuffer").pointer,
                    (int) marshal(arena).integer("WGPUIndexFormat", o.get(2)), o.get(3) == null ? 0 : whole(o.get(3)),
                    o.get(4) == null ? UNDEFINED64 : whole(o.get(4)));
            case "draw" -> {
                int v = u32(o, 1, 0), i = u32(o, 2, 1);
                count(Integer.toUnsignedLong(v) * Integer.toUnsignedLong(i));
                abi.call(p + "Draw", pass, v, i, u32(o, 3, 0), u32(o, 4, 0));
            }
            case "indexed" -> {
                int v = u32(o, 1, 0), i = u32(o, 2, 1);
                count(Integer.toUnsignedLong(v) * Integer.toUnsignedLong(i));
                abi.call(p + "DrawIndexed", pass, v, i, u32(o, 3, 0), o.size() > 4 && o.get(4) != null
                        ? (int) number(o.get(4), Integer.MIN_VALUE, Integer.MAX_VALUE) : 0, u32(o, 5, 0));
            }
            case "indirect" -> abi.call(p + "DrawIndirect", pass, get(o.get(1), "WGPUBuffer").pointer, whole(o.get(2)));
            case "iindirect" -> abi.call(p + "DrawIndexedIndirect", pass, get(o.get(1), "WGPUBuffer").pointer, whole(o.get(2)));
            case "viewport" -> abi.call(p + "SetViewport", pass, o.get(1), o.get(2), o.get(3), o.get(4), o.get(5), o.get(6));
            case "scissor" -> abi.call(p + "SetScissorRect", pass, u32(o, 1, 0), u32(o, 2, 0), u32(o, 3, 0), u32(o, 4, 0));
            case "blend" -> abi.call(p + "SetBlendConstant", pass, marshal(arena).build("WGPUColor", o.get(1)));
            case "stencilref" -> abi.call(p + "SetStencilReference", pass, u32(o, 1, 0));
            default -> throw new IllegalArgumentException("comando desconhecido");
        }
    }

    private void compute(MemorySegment pass, List<?> o, Arena arena) {
        var p = "wgpuComputePassEncoder";
        switch ((String) o.get(0)) {
            case "pipeline" -> abi.call(p + "SetPipeline", pass, get(o.get(1), "WGPUComputePipeline").pointer);
            case "group" -> bindGroup("ComputePassEncoder", pass, o, arena);
            case "dispatch" -> {
                long x = whole(o.get(1)), y = u32(o, 2, 1), z = u32(o, 3, 1);
                if (x > 65535 || y > 65535 || z > 65535 || x * y * z > MAX_GROUPS || (groups += x * y * z) > MAX_GROUPS * 4) {
                    throw new IllegalArgumentException("dispatch grande demais");
                }
                abi.call(p + "DispatchWorkgroups", pass, (int) x, (int) y, (int) z);
            }
            case "dispatchind" -> abi.call(p + "DispatchWorkgroupsIndirect", pass, get(o.get(1), "WGPUBuffer").pointer, whole(o.get(2)));
            default -> throw new IllegalArgumentException("comando desconhecido");
        }
    }

    // ---- leitura ----

    /** mapeia para leitura, copia e desmapeia; espera a placa terminar */
    private byte[] map(MemorySegment buffer, long offset, long size, Arena arena) {
        mapped = null;
        abi.call("wgpuBufferMapAsync", buffer, abi.value("WGPUMapMode", "Read"), offset, size,
                info(arena, "WGPUBufferMapCallbackInfo", "onMap", "i", "WGPUStringView", "p", "p"));
        abi.call("wgpuDevicePoll", device, true, null);
        abi.call("wgpuInstanceProcessEvents", instance);
        if (mapped == null || mapped != 1) throw new IllegalArgumentException("mapAsync: " + message);
        var range = (MemorySegment) abi.call("wgpuBufferGetConstMappedRange", buffer, offset, size);
        var out = range.reinterpret(size).toArray(ValueLayout.JAVA_BYTE);
        abi.call("wgpuBufferUnmap", buffer);
        return out;
    }

    @Override
    public Frame frame(int id) {
        var texture = objects.get(id);
        if (texture == null || !texture.type.equals("WGPUTexture")) return null;
        int w = texture.width, h = texture.height, stride = (w * 4 + 255) / 256 * 256;
        long size = (long) stride * h;
        try (var arena = Arena.ofConfined()) {
            var m = marshal(arena);
            if (readbackSize != size) {
                if (readback != null) abi.call("wgpuBufferRelease", readback);
                readback = (MemorySegment) abi.call("wgpuDeviceCreateBuffer", device,
                        m.build("WGPUBufferDescriptor", Map.of("size", size, "usage", 0x1 | 0x8)));
                readbackSize = size;
            }
            var encoder = (MemorySegment) abi.call("wgpuDeviceCreateCommandEncoder", device, null);
            var from = m.build("WGPUTexelCopyTextureInfo", null);
            from.set(ValueLayout.ADDRESS, 0, texture.pointer);
            var to = m.build("WGPUTexelCopyBufferInfo", Map.of("layout", Map.of("bytesPerRow", stride)));
            to.set(ValueLayout.ADDRESS, abi.struct("WGPUTexelCopyBufferInfo").field("buffer").offset(), readback);
            abi.call("wgpuCommandEncoderCopyTextureToBuffer", encoder, from, to, m.build("WGPUExtent3D", List.of(w, h)));
            var commands = arena.allocate(ValueLayout.ADDRESS);
            var copy = finish(encoder, arena);
            if (copy == null) return null;
            commands.set(ValueLayout.ADDRESS, 0, copy);
            abi.call("wgpuQueueSubmit", queue, 1, commands);
            abi.call("wgpuCommandBufferRelease", copy);
            abi.call("wgpuCommandEncoderRelease", encoder);
            var data = map(readback, 0, size, arena);
            var rgb = new byte[w * h * 3];
            boolean bgra = texture.format.startsWith("bgra");
            for (int y = 0; y < h; y++) {
                for (int x = 0, at = y * stride, out = y * w * 3; x < w; x++, at += 4, out += 3) {
                    rgb[out] = data[at + (bgra ? 2 : 0)];
                    rgb[out + 1] = data[at + 1];
                    rgb[out + 2] = data[at + (bgra ? 0 : 2)];
                }
            }
            if (lost != null) throw new IllegalStateException(lost);
            return new Frame(w, h, rgb);
        }
    }
}
