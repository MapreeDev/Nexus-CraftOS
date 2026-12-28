package dev.mapree.nexusrelay;

import java.util.Arrays;

/** The sound modes: what each one raises, cuts and never lets through. */
class ToneTest {
    private static final int RATE = 48000;

    public static void main(String[] args) {
        // nothing in, nothing out
        for (var mode : new String[] {"off", "normal", "bass", "voice", "night"}) {
            for (byte b : new Tone(mode).apply(new float[RATE])) check((b & 255) == 128, "silence in " + mode);
        }
        // off: only the change of format
        byte[] raw = new Tone("off").apply(new float[] {0, 0.5f, -0.5f, 1, -1, 2, -2});
        check(Arrays.equals(raw, new byte[] {(byte) 128, (byte) 192, 64, (byte) 255, 0, (byte) 255, 0}), "off: " + Arrays.toString(raw));
        // what DFPWM turns into noise is gone, and music stays
        double middle = heard("normal", 1000, 0.2);
        check(heard("normal", 18000, 0.2) < middle / 4, "extreme treble stays");
        check(heard("normal", 20, 0.2) < middle / 2, "rumble stays");
        check(heard("normal", 5000, 0.2) > middle * 0.8, "treble of the music lost");
        // each mode does what its name says, seen against a 1 kHz tone playing along
        check(balance("bass", 80) > balance("normal", 80) * 1.6, "bass: " + balance("bass", 80) + " x " + balance("normal", 80));
        check(balance("voice", 80) < balance("normal", 80) * 0.7, "voice keeps the bass");
        check(balance("voice", 2500) > balance("normal", 2500) * 1.1, "voice does not bring speech forward");
        // quiet comes up, and night brings loud and quiet closest
        double normal = heard("normal", 1000, 0.5) / heard("normal", 1000, 0.05), night = heard("night", 1000, 0.5) / heard("night", 1000, 0.05);
        check(normal < 6 && night < normal * 0.8, "10 times louder became " + normal + ", at night " + night);
        // a sudden loud part never passes the ceiling, nor is it simply cut flat
        float[] burst = tone(1000, 0.05, 3);
        float[] loud = tone(1000, 1, 1);
        System.arraycopy(loud, 0, burst, 2 * RATE, RATE);
        byte[] out = new Tone("night").apply(burst);
        int flat = 0;
        for (int i = 0; i < out.length; i++) {
            int v = (out[i] & 255) - 128;
            check(Math.abs(v) <= 122, "over the ceiling: " + v);
            if (i > 0 && Math.abs(v) >= 121 && out[i] == out[i - 1]) flat++;
        }
        check(flat < 3000, "cut flat: " + flat);
        // the same in pieces as in one go
        var whole = new Tone("bass").apply(burst);
        var tone = new Tone("bass");
        for (int at = 0, n = 1; at < burst.length; at += n, n = n * 3 % 5003 + 1) {
            int to = Math.min(burst.length, at + n);
            check(Arrays.equals(tone.apply(Arrays.copyOfRange(burst, at, to)), Arrays.copyOfRange(whole, at, to)), "piece at " + at);
        }
        check(Arrays.equals(new Tone("x").apply(burst), new Tone("normal").apply(burst)), "unknown mode is not normal");
        System.out.println("TONE OK");
    }

    private static float[] tone(double hz, double size, int secs) {
        float[] out = new float[RATE * secs];
        for (int i = 0; i < out.length; i++) out[i] = (float) (size * Math.sin(2 * Math.PI * hz * i / RATE));
        return out;
    }

    /** how much of hz there is in the last second */
    private static double amount(byte[] pcm, double hz) {
        double re = 0, im = 0;
        for (int i = pcm.length - RATE; i < pcm.length; i++) {
            double v = ((pcm[i] & 255) - 128) / 128.0;
            re += v * Math.cos(2 * Math.PI * hz * i / RATE);
            im += v * Math.sin(2 * Math.PI * hz * i / RATE);
        }
        return 2 * Math.hypot(re, im) / RATE;
    }

    // a tone alone: the leveler acts too, so the comparison is made with a gain it had time to reach
    private static double heard(String mode, double hz, double size) {
        float[] both = tone(1000, size, 4), one = tone(hz, size, 4);
        for (int i = 3 * RATE; i < both.length; i++) both[i] = one[i];
        byte[] out = new Tone(mode).apply(both);
        return amount(out, hz);
    }

    private static double balance(String mode, double hz) {
        float[] both = tone(1000, 0.15, 4), other = tone(hz, 0.15, 4);
        for (int i = 0; i < both.length; i++) both[i] += other[i];
        byte[] out = new Tone(mode).apply(both);
        return amount(out, hz) / amount(out, 1000);
    }

    private static void check(boolean ok, String what) {
        if (!ok) throw new AssertionError(what);
    }
}
