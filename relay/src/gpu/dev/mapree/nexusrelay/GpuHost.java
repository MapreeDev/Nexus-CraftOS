package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.regex.Pattern;

/**
 * O processo da placa de um computador. Pelo cano: "id caminho [tamanho_do_corpo]\n" + corpo; resposta como
 * a dos outros filhos. Um pedido de cada vez.
 * <pre>
 * /ok                                   o nome da placa
 * /b?c=ID&amp;s=LxA[,LxA]&amp;f=1&amp;p=RRGGBB,RRGGBB   corpo: lista de comandos ({@link Wire})
 * </pre>
 * Resposta do /b: 4 bytes (tamanho), {errors, reads} em Wire e, se o pedido tem s, o quadro do canvas c
 * em {@link Screen}. p: cores que entram na paleta (o resto da pagina).
 */
final class GpuHost {
    private static final Pattern SIZES = Pattern.compile("\\d{1,3}x\\d{1,3}(,\\d{1,3}x\\d{1,3}){0,2}");
    private static final Pattern COLORS = Pattern.compile("[0-9a-f]{6}(,[0-9a-f]{6}){0,3}");
    private static final int MAX_BODY = 8 << 20;

    private final GpuBackend gpu;
    private Screen screen = new Screen();
    private String colors = "";

    GpuHost(GpuBackend gpu) {
        this.gpu = gpu;
    }

    void pipe(InputStream in, PrintStream out) throws IOException {
        var input = new BufferedInputStream(in);
        while (true) {
            var head = new StringBuilder();
            for (int c = input.read(); c != '\n'; c = input.read()) {
                if (c < 0 || head.length() > 1000) return;
                head.append((char) c);
            }
            var part = head.toString().split(" ");
            int length = part.length > 2 ? Integer.parseInt(part[2]) : 0;
            if (length > MAX_BODY) return;
            var body = input.readNBytes(length);
            if (body.length < length) return;
            var r = handle(part[1], body);
            out.write((part[0] + " " + r.status() + " " + r.body().length + "\n").getBytes(StandardCharsets.UTF_8));
            out.write(r.body());
            out.flush();
        }
    }

    Reply handle(String target, byte[] body) {
        int mark = target.indexOf('?');
        var path = mark < 0 ? target : target.substring(0, mark);
        if (path.equals("/ok")) {
            try {
                return Reply.text(200, gpu.name());
            } catch (IllegalStateException e) {
                return Reply.text(502, e.getMessage());
            }
        }
        if (!path.equals("/b")) return Reply.text(404, "nada aqui");
        var q = new HashMap<String, String>();
        for (var pair : (mark < 0 ? "" : target.substring(mark + 1)).split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0) q.putIfAbsent(pair.substring(0, eq), pair.substring(eq + 1));
        }
        var sizes = sizes(q.getOrDefault("s", ""));
        var fixed = q.getOrDefault("p", "");
        if (sizes == null || !fixed.isEmpty() && !COLORS.matcher(fixed).matches() || !q.getOrDefault("c", "0").matches("\\d{1,9}")) {
            return Reply.text(400, "pedido inv\u00e1lido");
        }
        List<?> commands;
        try {
            commands = body.length == 0 ? List.of() : Wire.decode(body) instanceof List<?> l ? l : null;
        } catch (IllegalArgumentException e) {
            commands = null;
        }
        if (commands == null) return Reply.text(400, "pedido inv\u00e1lido");
        try {
            var reads = new LinkedHashMap<Integer, byte[]>();
            var errors = gpu.run(commands, reads);
            var list = new ArrayList<>();
            reads.forEach((id, data) -> list.add(List.of(id, data)));
            var head = Wire.encode(Map.of("errors", errors, "reads", list));
            var out = new ByteArrayOutputStream();
            for (int i = 0; i < 32; i += 8) out.write(head.length >>> i);
            out.writeBytes(head);
            if (sizes.length > 0) picture(out, sizes, Integer.parseInt(q.getOrDefault("c", "0")), fixed, "1".equals(q.get("f")));
            return new Reply(200, out.toByteArray(), "application/octet-stream");
        } catch (IllegalStateException e) {
            // a placa morreu: este processo nao serve mais
            System.err.println("[nexus-gpu] " + e.getMessage());
            return Reply.text(410, e.getMessage());
        }
    }

    private void picture(ByteArrayOutputStream out, int[][] sizes, int canvas, String fixed, boolean full) {
        var frame = gpu.frame(canvas);
        if (frame == null) return;
        if (!fixed.equals(colors)) {
            colors = fixed;
            var bytes = new ByteArrayOutputStream();
            for (var c : fixed.split(",")) if (!c.isEmpty()) bytes.writeBytes(HexFormat.of().parseHex(c));
            screen = new Screen(bytes.toByteArray());
        }
        full |= screen.resize(sizes);
        var dots = new byte[sizes.length][];
        for (int i = 0; i < sizes.length; i++) {
            dots[i] = Screen.dots(frame.rgb(), frame.width(), frame.height(), sizes[i][0] * 2, sizes[i][1] * 3);
        }
        screen.encode(dots, full, false, false, out);
    }

    private static int[][] sizes(String s) {
        if (s.isEmpty()) return new int[0][];
        if (!SIZES.matcher(s).matches()) return null;
        var out = new ArrayList<int[]>();
        for (var one : s.split(",")) {
            var p = one.split("x");
            int w = Integer.parseInt(p[0]), h = Integer.parseInt(p[1]);
            if (w < 1 || w > 164 || h < 1 || h > 81) return null;
            out.add(new int[] {w, h});
        }
        return out.toArray(int[][]::new);
    }
}
