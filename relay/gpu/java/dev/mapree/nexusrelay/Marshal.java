package dev.mapree.nexusrelay;

import java.lang.foreign.Arena;
import java.lang.foreign.MemorySegment;
import java.lang.foreign.ValueLayout;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.function.BiFunction;

/**
 * A WebGPU descriptor (a map from the page) for the C struct of the same name: the fields have the same
 * names. Objects only come in through {@link Wire.Ref}, and the resolver checks the type.
 */
final class Marshal {
    private static final long UNDEFINED32 = 0xFFFFFFFFL;
    private static final int MAX_LIST = 1000;
    /** what JavaScript assumes when the field is missing, where zero does not work */
    private static final Map<String, Object> DEFAULTS = Map.ofEntries(
            Map.entry("WGPUTextureDescriptor.mipLevelCount", 1), Map.entry("WGPUTextureDescriptor.sampleCount", 1),
            Map.entry("WGPUTextureDescriptor.dimension", "2d"), Map.entry("WGPUExtent3D.height", 1),
            Map.entry("WGPUExtent3D.depthOrArrayLayers", 1), Map.entry("WGPUColorTargetState.writeMask", 0xF),
            Map.entry("WGPUMultisampleState.count", 1), Map.entry("WGPUMultisampleState.mask", UNDEFINED32),
            Map.entry("WGPUDepthStencilState.stencilReadMask", UNDEFINED32), Map.entry("WGPUDepthStencilState.stencilWriteMask", UNDEFINED32),
            Map.entry("WGPUSamplerDescriptor.lodMaxClamp", 32), Map.entry("WGPUSamplerDescriptor.maxAnisotropy", 1),
            Map.entry("WGPURenderPassColorAttachment.depthSlice", UNDEFINED32),
            Map.entry("WGPUTextureViewDescriptor.mipLevelCount", UNDEFINED32), Map.entry("WGPUTextureViewDescriptor.arrayLayerCount", UNDEFINED32),
            Map.entry("WGPUBindGroupEntry.size", -1L),
            Map.entry("WGPUTexelCopyBufferLayout.bytesPerRow", UNDEFINED32), Map.entry("WGPUTexelCopyBufferLayout.rowsPerImage", UNDEFINED32),
            Map.entry("WGPUBlendComponent.operation", "add"), Map.entry("WGPUBlendComponent.srcFactor", "one"),
            Map.entry("WGPUBlendComponent.dstFactor", "zero"),
            Map.entry("WGPUPrimitiveState.topology", "triangle-list"), Map.entry("WGPUPrimitiveState.frontFace", "ccw"),
            Map.entry("WGPUPrimitiveState.cullMode", "none"),
            Map.entry("WGPUStencilFaceState.compare", "always"), Map.entry("WGPUStencilFaceState.failOp", "keep"),
            Map.entry("WGPUStencilFaceState.depthFailOp", "keep"), Map.entry("WGPUStencilFaceState.passOp", "keep"),
            Map.entry("WGPUBufferBindingLayout.type", "uniform"), Map.entry("WGPUSamplerBindingLayout.type", "filtering"),
            Map.entry("WGPUTextureBindingLayout.sampleType", "float"), Map.entry("WGPUTextureBindingLayout.viewDimension", "2d"),
            Map.entry("WGPUStorageTextureBindingLayout.access", "write-only"),
            Map.entry("WGPUStorageTextureBindingLayout.viewDimension", "2d"));
    /** structs inside another one that always apply, even when the descriptor says nothing */
    private static final Set<String> ALWAYS = Set.of("WGPUPrimitiveState", "WGPUMultisampleState", "WGPUStencilFaceState", "WGPUBlendComponent");

    private final Abi abi;
    private final Arena arena;
    private final BiFunction<String, Wire.Ref, MemorySegment> handles;

    Marshal(Abi abi, Arena arena, BiFunction<String, Wire.Ref, MemorySegment> handles) {
        this.abi = abi;
        this.arena = arena;
        this.handles = handles;
    }

    static IllegalArgumentException invalid(String what) {
        return new IllegalArgumentException("invalid descriptor: " + what);
    }

    /** a new struct, filled; value: Map, List (Color, Extent3D...) or null (only the defaults) */
    MemorySegment build(String name, Object value) {
        var s = abi.struct(name);
        var out = arena.allocate(s.layout());
        fill(s, out, value);
        return out;
    }

    MemorySegment string(String text) {
        var view = arena.allocate(abi.struct("WGPUStringView").layout());
        view(view, text);
        return view;
    }

    private void view(MemorySegment view, String text) {
        if (text == null) {
            view.set(ValueLayout.ADDRESS, 0, MemorySegment.NULL);
            view.set(ValueLayout.JAVA_LONG, 8, -1); // WGPU_STRLEN: no text
        } else {
            var bytes = text.getBytes(StandardCharsets.UTF_8);
            view.set(ValueLayout.ADDRESS, 0, bytes.length == 0 ? MemorySegment.NULL : arena.allocateFrom(ValueLayout.JAVA_BYTE, bytes));
            view.set(ValueLayout.JAVA_LONG, 8, bytes.length);
        }
    }

    private void fill(Abi.Struct s, MemorySegment out, Object value) {
        var map = map(s, value);
        for (int i = 0; i < s.fields().size(); i++) {
            var f = s.fields().get(i);
            if (f.name().equals("nextInChain") || f.name().equals("chain")) continue;
            var given = map.get(f.name());
            // a pair "xCount, const T *x"
            if (f.kind() == 'l' && f.name().endsWith("Count") && i + 1 < s.fields().size() && s.fields().get(i + 1).pointer()) {
                var array = s.fields().get(++i);
                var list = list(array.name(), map.get(array.name()));
                out.set(ValueLayout.JAVA_LONG, f.offset(), list.size());
                out.set(ValueLayout.ADDRESS, array.offset(), list.isEmpty() ? MemorySegment.NULL : array(array.type(), list));
                continue;
            }
            if (given == null) given = DEFAULTS.get(s.name() + "." + f.name());
            if (f.type().equals("WGPUStringView")) {
                if (given != null && !(given instanceof String)) throw invalid(f.name());
                view(out.asSlice(f.offset(), 16), (String) given);
            } else if (f.kind() == 's') {
                var inner = abi.struct(f.type());
                if (given != null || ALWAYS.contains(f.type())) fill(inner, out.asSlice(f.offset(), inner.size()), given);
            } else if (abi.isHandle(f.type()) && !f.pointer()) {
                out.set(ValueLayout.ADDRESS, f.offset(), handle(f.type(), given));
            } else if (f.kind() == 'p') {
                if (given != null) out.set(ValueLayout.ADDRESS, f.offset(), build(f.type(), given));
            } else {
                scalar(s, f, out, given);
            }
        }
    }

    private Map<?, ?> map(Abi.Struct s, Object value) {
        if (value == null) return Map.of();
        if (value instanceof Map<?, ?> m) return m;
        if (value instanceof List<?> l) {
            var out = new HashMap<String, Object>();
            int i = 0;
            for (var f : s.fields()) if (i < l.size()) out.put(f.name(), l.get(i++));
            return out;
        }
        throw invalid(s.name());
    }

    private static List<?> list(String name, Object value) {
        if (value == null) return List.of();
        // constants: {name: value} in JavaScript
        if (value instanceof Map<?, ?> m && name.equals("constants")) {
            value = m.entrySet().stream().map(e -> Map.of("key", e.getKey(), "value", e.getValue())).toList();
        }
        // an empty map and an empty list are the same table in Lua
        if (value instanceof Map<?, ?> m && m.isEmpty()) return List.of();
        if (!(value instanceof List<?> l) || l.size() > MAX_LIST) throw invalid(name);
        return l;
    }

    MemorySegment handle(String type, Object ref) {
        if (ref == null || "auto".equals(ref)) return MemorySegment.NULL;
        if (!(ref instanceof Wire.Ref r)) throw invalid(type);
        return handles.apply(type, r);
    }

    /** array of handles, enums or structs */
    private MemorySegment array(String type, List<?> list) {
        if (abi.isHandle(type)) {
            var out = arena.allocate(ValueLayout.ADDRESS, list.size());
            for (int i = 0; i < list.size(); i++) out.setAtIndex(ValueLayout.ADDRESS, i, handle(type, list.get(i)));
            return out;
        }
        if (abi.isEnum(type)) {
            var out = arena.allocate(ValueLayout.JAVA_INT, list.size());
            for (int i = 0; i < list.size(); i++) out.setAtIndex(ValueLayout.JAVA_INT, i, (int) integer(type, list.get(i)));
            return out;
        }
        var s = abi.struct(type);
        var out = arena.allocate(s.layout(), list.size());
        for (int i = 0; i < list.size(); i++) if (list.get(i) != null) fill(s, out.asSlice(i * s.size(), s.size()), list.get(i));
        return out;
    }

    long integer(String type, Object value) {
        if (value instanceof String name) {
            var known = abi.value(type, name);
            if (known == null) throw invalid(name);
            return known;
        }
        if (value instanceof Boolean b) return b ? 1 : 0;
        if (value instanceof Number n) {
            double d = n.doubleValue();
            if (value instanceof Long l && l == -1) return -1;
            if (!(d >= 0 && d <= 0x1p53)) throw invalid(type + " " + d);
            return (long) d;
        }
        throw invalid(type);
    }

    private void scalar(Abi.Struct s, Abi.Field f, MemorySegment out, Object given) {
        if (given == null) {
            // a missing enum in a present struct means "Undefined", which is not always zero
            var undefined = abi.isEnum(f.type()) ? abi.value(f.type(), "undefined") : null;
            if (undefined == null) return;
            given = undefined;
        }
        switch (f.kind()) {
            case 'f', 'd' -> {
                if (!(given instanceof Number n)) throw invalid(f.name());
                if (f.kind() == 'f') out.set(ValueLayout.JAVA_FLOAT, f.offset(), n.floatValue());
                else out.set(ValueLayout.JAVA_DOUBLE, f.offset(), n.doubleValue());
            }
            case 'i' -> {
                // depthBias is the only signed one
                long v = f.type().equals("int32_t") && given instanceof Number n ? n.intValue() : integer(f.type(), given);
                out.set(ValueLayout.JAVA_INT, f.offset(), (int) v);
            }
            case 'h' -> out.set(ValueLayout.JAVA_SHORT, f.offset(), (short) integer(f.type(), given));
            case 'l' -> out.set(ValueLayout.JAVA_LONG, f.offset(), integer(f.type(), given));
            default -> throw new IllegalStateException(s.name() + "." + f.name());
        }
    }
}
