package dev.mapree.nexusrelay;

import java.lang.foreign.*;
import java.lang.invoke.MethodHandle;
import java.lang.invoke.MethodHandles;
import java.lang.invoke.MethodType;
import java.util.*;
import java.util.regex.Pattern;

/**
 * The wgpu-native ABI is read from its own headers (webgpu.h and wgpu.h of the version pinned in deps.txt):
 * structs (with the C offsets), enums, flags and functions. No number is copied by hand.
 */
final class Abi {
    /** kind: 'p' pointer, 'i' 32 bits, 'h' 16, 'l' 64, 'f' float, 'd' double, 's' struct, 'v' nothing */
    record Field(String name, char kind, String type, boolean pointer, long offset) {}

    record Struct(String name, List<Field> fields, long size, long align, MemoryLayout layout) {
        Field field(String n) {
            for (var f : fields) if (f.name.equals(n)) return f;
            throw new IllegalStateException(name + " has no field " + n);
        }
    }

    private record Fn(char ret, String retType, List<Field> args) {}

    private static final Pattern HANDLE = Pattern.compile("typedef struct WGPU\\w+Impl\\s*\\*\\s*(WGPU\\w+)");
    private static final Pattern FLAGS = Pattern.compile("typedef WGPUFlags (WGPU\\w+)\\s*;");
    private static final Pattern ENUM = Pattern.compile("typedef enum (WGPU\\w+)\\s*\\{(.*?)\\}", Pattern.DOTALL);
    private static final Pattern CONSTANT = Pattern.compile("static const (WGPU\\w+) (WGPU\\w+)\\s*=\\s*([^;]+);");
    private static final Pattern STRUCT = Pattern.compile("typedef struct (WGPU\\w+)\\s*\\{(.*?)\\}\\s*WGPU\\w+", Pattern.DOTALL);
    private static final Pattern FUNCTION = Pattern.compile("(?:WGPU_EXPORT\\s+|(?<=\\n))([\\w ]+?\\**)\\s*(wgpu[A-Z]\\w+)\\(([^)]*)\\)\\s*(?:WGPU_FUNCTION_ATTRIBUTE)?;");

    private final Set<String> handles = new HashSet<>(), flags = new HashSet<>();
    private final Map<String, Map<String, Long>> enums = new HashMap<>();
    private final Map<String, String> bodies = new HashMap<>();
    private final Map<String, Struct> structs = new HashMap<>();
    private final Map<String, Fn> functions = new HashMap<>();
    private final Map<String, MethodHandle> linked = new HashMap<>();
    private SymbolLookup library;

    Abi(String... headers) {
        var text = new StringBuilder("\n");
        for (var h : headers) text.append(h.replaceAll("(?s)/\\*.*?\\*/", "").replaceAll("//[^\n]*", "")).append('\n');
        var src = text.toString().replaceAll("WGPU_(NULLABLE|NONNULL|STRUCTURE_ATTRIBUTE|ENUM_ATTRIBUTE|OBJECT_ATTRIBUTE)\\b", "");
        var m = HANDLE.matcher(src);
        while (m.find()) handles.add(m.group(1));
        m = FLAGS.matcher(src);
        while (m.find()) flags.add(m.group(1));
        m = ENUM.matcher(src);
        while (m.find()) {
            var values = enums.computeIfAbsent(m.group(1), k -> new HashMap<>());
            for (var one : m.group(2).split(",")) {
                var p = one.split("=");
                if (p.length < 2) continue;
                var name = p[0].strip();
                values.put(plain(name.substring(name.indexOf('_') + 1)), number(p[1]));
            }
        }
        m = CONSTANT.matcher(src);
        while (m.find()) {
            var name = m.group(2);
            enums.computeIfAbsent(m.group(1), k -> new HashMap<>()).put(plain(name.substring(name.indexOf('_') + 1)), number(m.group(3)));
        }
        m = STRUCT.matcher(src);
        while (m.find()) bodies.put(m.group(1), m.group(2));
        m = FUNCTION.matcher(src);
        while (m.find()) {
            var ret = field("", m.group(1).strip() + " x", 0);
            var args = new ArrayList<Field>();
            for (var a : m.group(3).split(",")) if (!a.isBlank() && !a.strip().equals("void")) args.add(field(m.group(2), a.strip(), 0));
            functions.put(m.group(2), new Fn(ret.kind, ret.type, args));
        }
    }

    /** "triangle-list", "TriangleList" and "rgba8unorm" against the C name: only letters and digits, no case */
    static String plain(String s) {
        var b = new StringBuilder(s.length());
        for (int i = 0; i < s.length(); i++) {
            char c = s.charAt(i);
            if (Character.isLetterOrDigit(c)) b.append(Character.toLowerCase(c));
        }
        return b.toString();
    }

    private static long number(String expression) {
        long sum = 0;
        for (var term : expression.replaceAll("[()\\s]", "").split("\\|")) {
            var p = term.split("<<");
            long v = Long.decode(p[0].replaceAll("[uUlL]+$", ""));
            sum |= p.length > 1 ? v << Integer.parseInt(p[1].replaceAll("[uUlL]+$", "")) : v;
        }
        return sum;
    }

    /** a "type name" declaration (field or argument) */
    private Field field(String owner, String declaration, long offset) {
        boolean pointer = declaration.contains("*");
        var words = declaration.replace("*", " ").replaceAll("\\b(const|struct)\\b", " ").strip().split("\\s+");
        String type = words[0], name = words[words.length - 1];
        char kind = pointer || handles.contains(type) || type.endsWith("Callback") ? 'p' : switch (type) {
            case "uint64_t", "int64_t", "size_t", "WGPUFlags", "WGPUSubmissionIndex" -> 'l';
            case "uint32_t", "int32_t", "WGPUBool" -> 'i';
            case "uint16_t" -> 'h';
            case "float" -> 'f';
            case "double" -> 'd';
            case "void" -> 'v';
            default -> flags.contains(type) ? 'l' : enums.containsKey(type) ? 'i' : 's';
        };
        return new Field(name, kind, type, pointer, offset);
    }

    Struct struct(String name) {
        var known = structs.get(name);
        if (known != null) return known;
        var body = bodies.get(name);
        if (body == null) throw new IllegalStateException("unknown struct: " + name);
        var fields = new ArrayList<Field>();
        var layouts = new ArrayList<MemoryLayout>();
        long at = 0, align = 1;
        for (var line : body.split(";")) {
            if (line.isBlank()) continue;
            var f = field(name, line.strip(), 0);
            MemoryLayout layout = f.kind == 's' ? struct(f.type).layout : layout(f.kind);
            long a = f.kind == 's' ? struct(f.type).align : layout.byteAlignment();
            long pad = (a - at % a) % a;
            if (pad > 0) layouts.add(MemoryLayout.paddingLayout(pad));
            at += pad;
            fields.add(new Field(f.name, f.kind, f.type, f.pointer, at));
            layouts.add(layout);
            at += layout.byteSize();
            align = Math.max(align, a);
        }
        long pad = (align - at % align) % align;
        if (pad > 0) layouts.add(MemoryLayout.paddingLayout(pad));
        var s = new Struct(name, fields, at + pad, align, MemoryLayout.structLayout(layouts.toArray(MemoryLayout[]::new)));
        structs.put(name, s);
        return s;
    }

    Set<String> structNames() {
        return bodies.keySet();
    }

    boolean isHandle(String type) {
        return handles.contains(type);
    }

    boolean isEnum(String type) {
        return enums.containsKey(type) && !flags.contains(type);
    }

    /** the value of a JavaScript name in an enum or flag; null: it does not exist */
    Long value(String type, String name) {
        var v = enums.get(type);
        return v == null ? null : v.get(plain(name));
    }

    static MemoryLayout layout(char kind) {
        return switch (kind) {
            case 'p' -> ValueLayout.ADDRESS;
            case 'i' -> ValueLayout.JAVA_INT;
            case 'h' -> ValueLayout.JAVA_SHORT;
            case 'l' -> ValueLayout.JAVA_LONG;
            case 'f' -> ValueLayout.JAVA_FLOAT;
            case 'd' -> ValueLayout.JAVA_DOUBLE;
            default -> throw new IllegalStateException("tipo " + kind);
        };
    }

    void load(java.nio.file.Path path) {
        library = SymbolLookup.libraryLookup(path, Arena.global());
    }

    /** calls the function; pointer is MemorySegment (null means NULL), integer is Number */
    Object call(String name, Object... args) {
        var fn = functions.get(name);
        if (fn == null) throw new IllegalStateException("unknown function: " + name);
        var handle = linked.computeIfAbsent(name, this::link);
        var given = new Object[args.length];
        for (int i = 0; i < args.length; i++) {
            var a = fn.args.get(i);
            given[i] = switch (a.kind) {
                case 'p' -> args[i] == null ? MemorySegment.NULL : args[i];
                case 'i' -> args[i] instanceof Boolean b ? (b ? 1 : 0) : (int) ((Number) args[i]).longValue();
                case 'l' -> ((Number) args[i]).longValue();
                case 'f' -> ((Number) args[i]).floatValue();
                default -> args[i];
            };
        }
        try {
            return handle.invokeWithArguments(given);
        } catch (RuntimeException | Error e) {
            throw e;
        } catch (Throwable e) {
            throw new IllegalStateException(name, e);
        }
    }

    private MethodHandle link(String name) {
        var fn = functions.get(name);
        var args = fn.args.stream().map(a -> a.kind == 's' ? struct(a.type).layout : layout(a.kind)).toArray(MemoryLayout[]::new);
        var descriptor = fn.ret == 'v' ? FunctionDescriptor.ofVoid(args)
                : FunctionDescriptor.of(fn.ret == 's' ? struct(fn.retType).layout : layout(fn.ret), args);
        var address = library.find(name).orElseThrow(() -> new IllegalStateException("the library has no " + name));
        var handle = Linker.nativeLinker().downcallHandle(address, descriptor);
        // returning a struct needs an allocator: the ones we use (WGPUFuture) are discarded
        return fn.ret == 's' ? MethodHandles.insertArguments(handle, 0, (SegmentAllocator) Arena.ofAuto()) : handle;
    }

    /** a C function pointer that calls target (a struct by value arrives as a MemorySegment) */
    MemorySegment callback(Object target, String method, String... arguments) {
        var layouts = new MemoryLayout[arguments.length];
        var types = new Class<?>[arguments.length];
        for (int i = 0; i < arguments.length; i++) {
            boolean struct = arguments[i].startsWith("WGPU");
            layouts[i] = struct ? struct(arguments[i]).layout : layout(arguments[i].charAt(0));
            types[i] = struct || arguments[i].equals("p") ? MemorySegment.class : int.class;
        }
        try {
            var handle = MethodHandles.lookup().findVirtual(target.getClass(), method, MethodType.methodType(void.class, types)).bindTo(target);
            return Linker.nativeLinker().upcallStub(handle, FunctionDescriptor.ofVoid(layouts), Arena.global());
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException(e);
        }
    }
}
