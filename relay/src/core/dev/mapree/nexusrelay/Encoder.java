package dev.mapree.nexusrelay;

import java.util.*;

/**
 * Port of encode() from video/server.py. A frame is RGB at (w*2) x (h*3) dots;
 * each 2x3 dot cell becomes a block character with foreground and background.
 */
final class Encoder {
    private static final float[] BAYER = bayer();
    private static final byte[] HEX = "0123456789abcdef".getBytes();
    private static final float[] W3 = {3, 6, 1};

    private static float[] bayer() {
        int[] m = {0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5};
        float[] r = new float[16];
        for (int i = 0; i < 16; i++) r[i] = (m[i] - 7.5f) * .56f;
        return r;
    }

    /** a group of frames: palette (48 bytes) + per frame and row: text, foreground, background */
    static byte[] encode(List<byte[]> frames, int w, int h) {
        byte[] pal = palette(frames, w, h);
        byte[] out = new byte[48 + frames.size() * w * h * 3];
        System.arraycopy(pal, 0, out, 0, 48);
        for (int i = 0; i < frames.size(); i++) cells(frames.get(i), w, h, pal, out, 48 + i * w * h * 3);
        return out;
    }

    static void cells(byte[] rgb, int w, int h, byte[] pal, byte[] out, int off) {
        float[] p = new float[48], sq = new float[16];
        for (int c = 0; c < 16; c++) {
            for (int k = 0; k < 3; k++) {
                p[c * 3 + k] = pal[c * 3 + k] & 255;
                sq[c] += p[c * 3 + k] * p[c * 3 + k] * W3[k];
            }
        }
        float[][] d = new float[6][16];
        int[] votes = new int[16], best = new int[4];
        double[] score = new double[16];
        for (int y = 0; y < h; y++) {
            for (int x = 0; x < w; x++) {
                Arrays.fill(votes, 0);
                for (int s = 0; s < 6; s++) {
                    int px = x * 2 + s % 2, py = y * 3 + s / 2;
                    int at = (py * w * 2 + px) * 3;
                    float dither = BAYER[(py & 3) * 4 + (px & 3)];
                    float r = clip((rgb[at] & 255) + dither), g = clip((rgb[at + 1] & 255) + dither), b = clip((rgb[at + 2] & 255) + dither);
                    float own = r * r * 3 + g * g * 6 + b * b;
                    int min = 0;
                    for (int c = 0; c < 16; c++) {
                        d[s][c] = own - 2 * (r * 3 * p[c * 3] + g * 6 * p[c * 3 + 1] + b * p[c * 3 + 2]) + sq[c];
                        if (d[s][c] < d[s][min]) min = c;
                    }
                    votes[min]++;
                }
                // the 4 most promising colors, and from them the pair with the least error
                for (int c = 0; c < 16; c++) {
                    float sum = 0;
                    for (int s = 0; s < 6; s++) sum += d[s][c];
                    score[c] = votes[c] * 1e6 - sum / 6;
                }
                int used = 0;
                for (int n = 0; n < 4; n++) {
                    int top = -1;
                    for (int c = 0; c < 16; c++) {
                        if ((used >> c & 1) == 0 && (top < 0 || score[c] > score[top])) top = c;
                    }
                    used |= 1 << top;
                    best[n] = top;
                }
                int a = best[0], b = best[1];
                float err = Float.MAX_VALUE;
                for (int i = 0; i < 4; i++) {
                    for (int j = i + 1; j < 4; j++) {
                        float e = 0;
                        for (int s = 0; s < 6; s++) e += Math.min(d[s][best[i]], d[s][best[j]]);
                        if (e < err) {
                            err = e;
                            a = best[i];
                            b = best[j];
                        }
                    }
                }
                boolean flip = d[5][b] < d[5][a]; // the 6th dot only exists when inverted
                int text = 128;
                for (int s = 0; s < 5; s++) {
                    if ((d[s][b] < d[s][a]) != flip) text += 1 << s;
                }
                int at = off + y * w * 3;
                out[at + x] = (byte) text;
                out[at + w + x] = HEX[flip ? a : b];
                out[at + 2 * w + x] = HEX[flip ? b : a];
            }
        }
    }

    private static float clip(float v) {
        return v < 0 ? 0 : v > 255 ? 255 : v;
    }

    /** median cut + k-means (like Pillow's quantize); 0 = lightest, f = darkest */
    static byte[] palette(List<byte[]> frames, int w, int h) {
        List<int[]> sample = new ArrayList<>();
        int step = Math.max(1, frames.size() / 3);
        for (int i = 0; i < frames.size(); i += step) {
            byte[] f = frames.get(i);
            for (int y = 0; y < h * 3; y += 2) {
                for (int x = 0; x < w * 2; x += 2) {
                    int at = (y * w * 2 + x) * 3;
                    sample.add(new int[] {f[at] & 255, f[at + 1] & 255, f[at + 2] & 255});
                }
            }
        }
        int skip = Math.max(1, sample.size() / 16000);
        int[][] px = new int[(sample.size() + skip - 1) / skip][];
        for (int i = 0; i < px.length; i++) px[i] = sample.get(i * skip);
        return palette(px, 16);
    }

    /** the n colors (up to 16) of a sample of {r, g, b} dots; unused slots of the 16 are black, at the end */
    static byte[] palette(int[][] px, int n) {
        List<int[]> boxes = new ArrayList<>(); // {start, end, channel, range}
        int[][] order = px.clone();
        boxes.add(box(order, 0, order.length));
        while (boxes.size() < n) {
            int[] pick = null;
            for (int[] b : boxes) {
                if (b[3] > 0 && (pick == null || (long) b[3] * (b[1] - b[0]) > (long) pick[3] * (pick[1] - pick[0]))) pick = b;
            }
            if (pick == null) break;
            int ch = pick[2];
            Arrays.sort(order, pick[0], pick[1], Comparator.comparingInt(c -> c[ch]));
            int mid = (pick[0] + pick[1]) / 2, v = order[mid][ch];
            int cut = mid;
            while (cut > pick[0] && order[cut - 1][ch] == v) cut--;
            if (cut == pick[0]) {
                while (cut < pick[1] && order[cut][ch] == v) cut++;
            }
            boxes.remove(pick);
            boxes.add(box(order, pick[0], cut));
            boxes.add(box(order, cut, pick[1]));
        }
        float[][] center = new float[boxes.size()][3];
        for (int i = 0; i < center.length; i++) {
            int[] b = boxes.get(i);
            for (int j = b[0]; j < b[1]; j++) {
                for (int k = 0; k < 3; k++) center[i][k] += (float) order[j][k] / (b[1] - b[0]);
            }
        }
        int[] owner = new int[px.length];
        for (int round = 0; round < 12; round++) {
            long[][] sum = new long[center.length][4];
            int changed = 0;
            for (int i = 0; i < px.length; i++) {
                int near = 0;
                float min = Float.MAX_VALUE;
                for (int c = 0; c < center.length; c++) {
                    float r = px[i][0] - center[c][0], g = px[i][1] - center[c][1], b = px[i][2] - center[c][2];
                    float e = r * r + g * g + b * b;
                    if (e < min) {
                        min = e;
                        near = c;
                    }
                }
                if (owner[i] != near) changed++;
                owner[i] = near;
                for (int k = 0; k < 3; k++) sum[near][k] += px[i][k];
                sum[near][3]++;
            }
            for (int c = 0; c < center.length; c++) {
                for (int k = 0; k < 3; k++) {
                    if (sum[c][3] > 0) center[c][k] = (float) sum[c][k] / sum[c][3];
                }
            }
            if (changed <= 3) break;
        }
        float[][] sorted = new float[16][3];
        for (int i = 0; i < center.length; i++) sorted[i] = center[i];
        Arrays.sort(sorted, Comparator.comparingDouble(c -> -(.3 * c[0] + .59 * c[1] + .11 * c[2])));
        byte[] pal = new byte[48];
        for (int i = 0; i < 48; i++) pal[i] = (byte) Math.round(sorted[i / 3][i % 3]);
        return pal;
    }

    private static int[] box(int[][] px, int from, int to) {
        int[] lo = {255, 255, 255}, hi = {0, 0, 0};
        for (int i = from; i < to; i++) {
            for (int k = 0; k < 3; k++) {
                lo[k] = Math.min(lo[k], px[i][k]);
                hi[k] = Math.max(hi[k], px[i][k]);
            }
        }
        int ch = 0;
        for (int k = 1; k < 3; k++) {
            if (hi[k] - lo[k] > hi[ch] - lo[ch]) ch = k;
        }
        return new int[] {from, to, ch, Math.max(0, hi[ch] - lo[ch])};
    }
}
