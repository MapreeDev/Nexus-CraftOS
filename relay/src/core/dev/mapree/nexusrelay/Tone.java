package dev.mapree.nexusrelay;

import java.util.List;
import java.util.Map;

/**
 * Prepares the sound for DFPWM, which has 1 bit per sample: extreme treble and rumble only turn into noise,
 * and quiet music sinks in it. Mono 48 kHz in and out; keeps its state from one piece to the next.
 */
final class Tone {
    private static final int RATE = Media.RATE, AHEAD = 240; // the limiter sees peaks 5 ms before they leave
    private static final double CEILING = 0.95, MOST = 4, LEAST = 0.25;

    /** target: loudness (RMS) the leveler aims at; pull: how hard, 0 to 1 */
    private record Mode(double target, double pull, double[]... shelvesAndPeaks) {}

    // {frequency, gain in dB} is a low shelf; {frequency, gain in dB, Q} is a peak
    private static final Map<String, Mode> MODES = Map.of(
            "normal", new Mode(0.2, 0.6),
            "bass", new Mode(0.2, 0.6, new double[] {140, 6}, new double[] {400, -2, 1}),
            "voice", new Mode(0.2, 0.6, new double[] {180, -6}, new double[] {2500, 4, 0.8}),
            "night", new Mode(0.16, 1, new double[] {140, -3}));

    private final Mode mode; // null: untouched
    private final List<Biquad> filters;
    private double power, gain = 1;
    // limiter: the lowest gain any of the last AHEAD samples needs, averaged over as many
    private final double[] late = new double[AHEAD], needs = new double[AHEAD], smooth = new double[AHEAD];
    private final long[] when = new long[AHEAD];
    private int head, count;
    private long now;
    private double release = 1, sum = AHEAD;

    /** name: normal, bass, voice, night or off; anything else is normal */
    Tone(String name) {
        mode = "off".equals(name) ? null : MODES.getOrDefault(name, MODES.get("normal"));
        java.util.Arrays.fill(smooth, 1);
        if (mode == null) {
            filters = List.of();
            return;
        }
        power = mode.target * mode.target;
        filters = new java.util.ArrayList<>();
        filters.add(Biquad.highpass(55, Math.sqrt(0.5)));
        for (var e : mode.shelvesAndPeaks) filters.add(e.length == 2 ? Biquad.lowShelf(e[0], e[1]) : Biquad.peak(e[0], e[1], e[2]));
        filters.add(Biquad.lowpass(11000, 0.541)); // the two make a 4th order Butterworth
        filters.add(Biquad.lowpass(11000, 1.307));
    }

    /** PCM from -1 to 1 -> PCM u8, the same length */
    byte[] apply(float[] in) {
        byte[] out = new byte[in.length];
        for (int i = 0; i < in.length; i++) {
            double x = mode == null ? in[i] : limit(level(filter(in[i])));
            out[i] = (byte) (Math.max(-128, Math.min(127, Math.round(x * 128))) + 128);
        }
        return out;
    }

    private double filter(double x) {
        for (var f : filters) x = f.next(x);
        return x;
    }

    private double level(double x) {
        if (x * x > 1e-6) power += (x * x - power) / (RATE * 0.8); // silence does not raise the gain
        double want = Math.pow(mode.target / Math.sqrt(power + 1e-9), mode.pull);
        gain += (Math.max(LEAST, Math.min(MOST, want)) - gain) / (RATE * 0.05);
        return x * gain;
    }

    private double limit(double x) {
        double need = Math.min(1, CEILING / Math.max(1e-9, Math.abs(x)));
        // queue of candidates in rising order: the first is the lowest of the window
        if (count > 0 && when[head] <= now - AHEAD) {
            head = (head + 1) % AHEAD;
            count--;
        }
        while (count > 0 && needs[(head + count - 1) % AHEAD] >= need) count--;
        int last = (head + count++) % AHEAD;
        needs[last] = need;
        when[last] = now;
        release = Math.min(needs[head], release + (1 - release) / (RATE * 0.12));
        int at = (int) (now % AHEAD), next = (int) ((now + 1) % AHEAD);
        sum += release - smooth[at];
        smooth[at] = release;
        late[at] = x;
        now++;
        return Math.max(-CEILING, Math.min(CEILING, late[next] * sum / AHEAD));
    }

    /** second order filter (the RBJ cookbook) */
    private static final class Biquad {
        private final double b0, b1, b2, a1, a2;
        private double z1, z2;

        private Biquad(double b0, double b1, double b2, double a0, double a1, double a2) {
            this.b0 = b0 / a0;
            this.b1 = b1 / a0;
            this.b2 = b2 / a0;
            this.a1 = a1 / a0;
            this.a2 = a2 / a0;
        }

        double next(double x) {
            double y = b0 * x + z1;
            z1 = b1 * x - a1 * y + z2;
            z2 = b2 * x - a2 * y;
            return y;
        }

        private static double cos(double f) {
            return Math.cos(2 * Math.PI * f / RATE);
        }

        private static double alpha(double f, double q) {
            return Math.sin(2 * Math.PI * f / RATE) / (2 * q);
        }

        static Biquad lowpass(double f, double q) {
            double c = cos(f), a = alpha(f, q);
            return new Biquad((1 - c) / 2, 1 - c, (1 - c) / 2, 1 + a, -2 * c, 1 - a);
        }

        static Biquad highpass(double f, double q) {
            double c = cos(f), a = alpha(f, q);
            return new Biquad((1 + c) / 2, -1 - c, (1 + c) / 2, 1 + a, -2 * c, 1 - a);
        }

        static Biquad peak(double f, double db, double q) {
            double c = cos(f), a = alpha(f, q), g = Math.pow(10, db / 40);
            return new Biquad(1 + a * g, -2 * c, 1 - a * g, 1 + a / g, -2 * c, 1 - a / g);
        }

        static Biquad lowShelf(double f, double db) {
            double c = cos(f), g = Math.pow(10, db / 40), r = 2 * Math.sqrt(g) * alpha(f, Math.sqrt(0.5));
            return new Biquad(g * (g + 1 - (g - 1) * c + r), 2 * g * (g - 1 - (g + 1) * c), g * (g + 1 - (g - 1) * c - r),
                    g + 1 + (g - 1) * c + r, -2 * (g - 1 + (g + 1) * c), g + 1 + (g - 1) * c - r);
        }
    }
}
