package dev.mapree.nexusrelay;

/** DFPWM1a, the same as ffmpeg's encoder. Input: PCM u8 mono 48 kHz. */
final class Dfpwm {
    private int charge, strength, last;

    /** len is a multiple of 8 */
    byte[] encode(byte[] pcm, int len) {
        byte[] out = new byte[len / 8];
        int bits = 0;
        for (int i = 0; i < len; i++) {
            int v = (pcm[i] & 255) - 128;
            int t = v > charge || (v == charge && v == 127) ? 127 : -128;
            bits = (bits >> 1) | (t > 0 ? 0x80 : 0);
            int q = charge + ((strength * (t - charge) + 512) >> 10);
            if (q == charge && q != t) q += t == 127 ? 1 : -1;
            charge = q;
            int target = t != last ? 0 : 1023;
            if (strength != target) strength += target != 0 ? 1 : -1;
            if (strength < 8) strength = 8;
            last = t;
            if (i % 8 == 7) out[i / 8] = (byte) bits;
        }
        return out;
    }
}
