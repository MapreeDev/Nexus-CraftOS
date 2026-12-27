package dev.mapree.nexusrelay;

import java.io.ByteArrayOutputStream;
import java.util.*;

/**
 * O que um computador tem na tela: cada quadro vira letras nas 16 cores e so o que mudou e mandado
 * (o Doom e o WebGPU). Por tamanho: 1 byte (1: vem a paleta), 48 bytes de paleta, 1 byte de linhas e por
 * linha: y, x, n, texto, frente, fundo.
 */
final class Screen {
    /** o que o computador tem na tela, por tamanho pedido */
    private static final class Sent {
        int w, h;
        /** a text goes over this one: its cells are sent again when the text changes */
        boolean small;
        byte[] cells;
    }

    /** the color of the text over a small screen ("e" on the computer) */
    private static final int WHITE = 14;

    private final List<Sent> sent = new ArrayList<>();
    /** as cores que a paleta tem de ter, depois das do quadro */
    private final byte[] fixed;
    private byte[] palette, target;
    private double fit; // erro das cores quando foram escolhidas
    private int age;

    Screen() {
        this(new byte[0]);
    }

    /** fixed: cores {r, g, b, ...} que ocupam as ultimas posicoes (o que a pagina em volta usa) */
    Screen(byte[] fixed) {
        this.fixed = fixed;
    }

    /** tamanhos diferentes dos do pedido anterior: recomeca */
    boolean resize(int[][] sizes) {
        boolean same = sizes.length == sent.size();
        for (int i = 0; same && i < sizes.length; i++) {
            var s = sent.get(i);
            same = sizes[i][0] == s.w && sizes[i][1] == s.h && small(sizes[i]) == s.small;
        }
        if (same) return false;
        sent.clear();
        for (var s : sizes) {
            var n = new Sent();
            n.w = s[0];
            n.h = s[1];
            n.small = small(s);
            sent.add(n);
        }
        return true;
    }

    private static boolean small(int[] size) {
        return size.length > 2 && size[2] == 1;
    }

    /** sends the small screens whole again */
    void redrawSmall() {
        for (var s : sent) if (s.small) s.cells = null;
    }

    /**
     * text: one color is kept white for the text written over the picture.
     * dots[i]: o quadro em (w*2) x (h*3) pontos RGB do tamanho i (os de {@link #resize}); cut: as cores
     * mudaram de uma vez (nada de transicao). Devolve se ha novidade.
     */
    boolean encode(byte[][] dots, boolean full, boolean cut, boolean text, ByteArrayOutputStream body) {
        var before = palette == null ? null : palette.clone();
        choose(dots[0], cut, text);
        boolean newPalette = full || !Arrays.equals(before, palette), news = newPalette;
        for (int i = 0; i < dots.length; i++) {
            var s = sent.get(i);
            int w = s.w, h = s.h;
            var cells = new byte[w * h * 3];
            Encoder.cells(dots[i], w, h, palette, cells, 0);
            body.write(newPalette ? 1 : 0);
            if (newPalette) body.writeBytes(palette);
            var rows = new ByteArrayOutputStream();
            int count = 0;
            for (int y = 0; y < h; y++) {
                int from = w, to = -1, row = y * w * 3;
                for (int x = 0; x < w; x++) {
                    if (full || s.cells == null || cells[row + x] != s.cells[row + x] || cells[row + w + x] != s.cells[row + w + x]
                            || cells[row + 2 * w + x] != s.cells[row + 2 * w + x]) {
                        from = Math.min(from, x);
                        to = x;
                    }
                }
                if (to < 0) continue;
                int n = to - from + 1;
                rows.write(y);
                rows.write(from);
                rows.write(n);
                for (int plane = 0; plane < 3; plane++) rows.write(cells, row + plane * w + from, n);
                count++;
            }
            s.cells = cells;
            body.write(count);
            body.writeBytes(rows.toByteArray());
            news |= count > 0;
        }
        return news;
    }

    /** um quadro RGB de sw x sh reduzido (media da area) para w x h pontos */
    static byte[] dots(byte[] rgb, int sw, int sh, int w, int h) {
        var out = new byte[w * h * 3];
        for (int y = 0; y < h; y++) {
            int y0 = y * sh / h, y1 = Math.max(y0 + 1, (y + 1) * sh / h);
            for (int x = 0; x < w; x++) {
                int x0 = x * sw / w, x1 = Math.max(x0 + 1, (x + 1) * sw / w), r = 0, g = 0, b = 0, n = (y1 - y0) * (x1 - x0);
                for (int sy = y0; sy < y1; sy++) {
                    for (int at = (sy * sw + x0) * 3, end = (sy * sw + x1) * 3; at < end; at += 3) {
                        r += rgb[at] & 255;
                        g += rgb[at + 1] & 255;
                        b += rgb[at + 2] & 255;
                    }
                }
                int at = (y * w + x) * 3;
                out[at] = (byte) (r / n);
                out[at + 1] = (byte) (g / n);
                out[at + 2] = (byte) (b / n);
            }
        }
        return out;
    }

    /**
     * As 16 cores. Cena nova (ou a paleta do jogo mudando): na hora, senao o quadro sai nas cores erradas.
     * Deriva pequena: conferida de vez em quando e levada aos poucos, para a tela nao piscar.
     */
    private void choose(byte[] rgb, boolean changed, boolean text) {
        double now = palette == null || changed ? 0 : error(rgb, target);
        boolean cut = palette == null || changed || now > fit * 1.6 + 8;
        if (cut || ++age >= 10) {
            age = 0;
            var candidate = sixteen(rgb, text);
            double better = error(rgb, candidate);
            if (cut || now > better * 1.25 + 3) {
                target = candidate;
                fit = better;
            }
            if (cut) palette = candidate.clone();
        }
        for (int i = 0; i < 48; i++) {
            int from = palette[i] & 255, to = target[i] & 255;
            palette[i] = (byte) (from + Math.max(-24, Math.min(24, to - from)));
        }
        if (text) Arrays.fill(palette, WHITE * 3, WHITE * 3 + 3, (byte) 255);
    }

    /**
     * 15 cores da cena mais o preto (barras, contornos), ou 16 menos as fixas. Cada cor pesa a raiz de quanto
     * aparece: senao o fundo leva quase todas e o detalhe pequeno (texto do menu, inimigo, item) some.
     */
    private byte[] sixteen(byte[] rgb, boolean text) {
        var found = new TreeMap<Integer, int[]>(); // cor em 15 bits -> {r, g, b, quantos}
        for (int at = 0; at < rgb.length; at += 3) {
            int r = rgb[at] & 255, g = rgb[at + 1] & 255, b = rgb[at + 2] & 255;
            var sum = found.computeIfAbsent((r >> 3) << 10 | (g >> 3) << 5 | b >> 3, k -> new int[4]);
            sum[0] += r;
            sum[1] += g;
            sum[2] += b;
            sum[3]++;
        }
        var sample = new ArrayList<int[]>();
        for (var sum : found.values()) {
            var color = new int[] {sum[0] / sum[3], sum[1] / sum[3], sum[2] / sum[3]};
            for (int i = (int) Math.ceil(Math.sqrt(sum[3])); i > 0; i--) sample.add(color);
        }
        var out = Encoder.palette(sample.toArray(int[][]::new), fixed.length > 0 ? 16 - fixed.length / 3 : text ? WHITE : 15);
        System.arraycopy(fixed, 0, out, 48 - fixed.length, fixed.length);
        return out;
    }

    /** distancia media ate a cor mais proxima, numa amostra */
    private static double error(byte[] rgb, byte[] pal) {
        double sum = 0;
        int n = 0;
        for (int at = 0; at < rgb.length; at += 3 * 7, n++) {
            int best = Integer.MAX_VALUE;
            for (int c = 0; c < 48; c += 3) {
                int r = (rgb[at] & 255) - (pal[c] & 255), g = (rgb[at + 1] & 255) - (pal[c + 1] & 255), b = (rgb[at + 2] & 255) - (pal[c + 2] & 255);
                best = Math.min(best, r * r + g * g + b * b);
            }
            sum += Math.sqrt(best);
        }
        return sum / n;
    }
}
