package dev.mapree.nexusrelay;

import java.util.*;

/**
 * Doom's music: the MIDI or MUS lumps of the WAD played by two-operator FM voices, as on the
 * AdLib card, with the instruments of the WAD's own GENMIDI lump. Pure Java; our own approximation of the chip (no
 * tremolo or vibrato). Not thread-safe: DoomHost is the user.
 */
final class DoomMusic {
    private static final int RATE = 48000, VOICES = 18, EVENTS = 200_000, INSTRUMENTS = 175, SIZE = 36;
    private static final int OFF = 0, ON = 1, PROGRAM = 2, VOLUME = 3, EXPRESSION = 4, BEND = 5, ALL_OFF = 6;
    private static final double[] SCALING = {0, 3, 1.5, 6}; // the level drops with the note's pitch
    private static final double[] MULTIPLE = {0.5, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 10, 12, 12, 15, 15};
    private static final float[][] WAVES = new float[4][1024];
    private static final float SILENT = 1e-4f;
    private static final float LOUD = 32; // a full voice, on the mixer's -128 to 127 scale

    static {
        for (int i = 0; i < 1024; i++) {
            float s = (float) Math.sin((i + 0.5) * Math.PI / 512);
            WAVES[0][i] = s;
            WAVES[1][i] = i < 512 ? s : 0;
            WAVES[2][i] = Math.abs(s);
            WAVES[3][i] = (i & 256) == 0 ? Math.abs(s) : 0;
        }
    }

    /** at: the sample where it happens */
    private record Event(long at, int type, int channel, int a, int b) {}

    private static final class Operator {
        float[] wave;
        int phase, step, mult;
        float level, full, env, attack, decay, sustain, release;
        double scaling; // KSL: dB per octave
        boolean held, rising;

        float next(int shift) {
            if (rising) {
                env += attack;
                if (env >= 1) {
                    env = 1;
                    rising = false;
                }
            } else if (env > sustain) {
                env = Math.max(sustain, env * decay);
            } else if (!held) {
                env *= release; // percussive: past the sustain, it keeps falling
            }
            float out = wave[((phase >>> 22) + shift) & 1023] * env * level;
            phase += step;
            return out;
        }
    }

    private static final class Voice {
        final Operator modulator = new Operator(), carrier = new Operator();
        int channel = -1, key;
        double pitch; // MIDI note, without the channel's bend
        float feedback, last, before;
        boolean additive, down;
        long age;
    }

    private static final class Channel {
        int program, volume = 100, expression = 127;
        double bend;
    }

    private final Voice[] voices = new Voice[VOICES];
    private final Channel[] channels = new Channel[16];
    private byte[] bank;
    private List<Event> events = List.of();
    private int next, master = 127;
    private long at, end, age;
    private boolean playing, looping, paused;

    DoomMusic() {
        for (int i = 0; i < VOICES; i++) voices[i] = new Voice();
        reset();
    }

    /** the GENMIDI lump; without it there is no music */
    void bank(byte[] lump) {
        bank = lump.length >= 8 + INSTRUMENTS * SIZE && new String(lump, 0, 8).equals("#OPL_II#") ? lump : null;
    }

    void song(byte[] lump) {
        stop();
        var found = new ArrayList<Event>();
        end = 0;
        try {
            if (starts(lump, "MThd")) midi(lump, found);
            else if (starts(lump, "MUS\u001a")) mus(lump, found);
        } catch (IndexOutOfBoundsException e) {
            // lump cut short: play what could be read
        }
        for (var e : found) end = Math.max(end, e.at);
        found.sort(Comparator.comparingLong(Event::at)); // stable: the order within the same tick is kept
        events = found;
    }

    void play(boolean loop) {
        stop();
        looping = loop;
        playing = bank != null && !events.isEmpty();
    }

    void stop() {
        playing = false;
        next = 0;
        at = 0;
        reset();
    }

    void pause(boolean on) {
        paused = on;
    }

    /** 0 a 127 */
    void volume(int v) {
        master = Math.max(0, Math.min(127, v));
    }

    /** is there anything to hear now */
    boolean active() {
        return playing && !paused && master > 0;
    }

    private void reset() {
        for (var v : voices) {
            v.channel = -1;
            v.down = false;
            v.carrier.env = 0;
            v.carrier.rising = false;
        }
        for (int i = 0; i < 16; i++) channels[i] = new Channel();
    }

    /** adds n samples to the mix */
    void render(int[] sum, int n) {
        if (!playing || paused) return;
        for (int done = 0; done < n; ) {
            while (next < events.size() && events.get(next).at <= at) event(events.get(next++));
            long until = n - done;
            if (next < events.size()) until = Math.min(until, events.get(next).at - at);
            else if (looping && end > 0) until = Math.min(until, Math.max(0, end - at));
            if (next >= events.size() && looping && end > 0 && at >= end) {
                next = 0;
                at = 0;
                reset();
                continue;
            }
            boolean sounding = false;
            float gain = LOUD * master / 127;
            for (var v : voices) {
                if (v.channel < 0) continue;
                for (int i = 0; i < until; i++) sum[done + i] += (int) (sample(v) * gain);
                if (!v.carrier.rising && v.carrier.env < SILENT) v.channel = -1;
                else sounding = true;
            }
            done += (int) until;
            at += until;
            // done: no events, no voices, and not repeating
            if (next >= events.size() && !sounding && !(looping && end > 0)) {
                playing = false;
                return;
            }
        }
    }

    private static float sample(Voice v) {
        var m = v.modulator;
        float mod = m.next((int) ((v.last + v.before) * v.feedback));
        v.before = v.last;
        v.last = mod;
        // the full output of the modulator shifts the carrier's phase by 4 cycles
        return v.additive ? mod + v.carrier.next(0) : v.carrier.next((int) (mod * 4096));
    }

    private void event(Event e) {
        var c = channels[e.channel];
        switch (e.type) {
            case ON -> on(e.channel, e.a, e.b);
            case OFF -> off(e.channel, e.a);
            case PROGRAM -> c.program = e.a;
            case VOLUME -> c.volume = e.a;
            case EXPRESSION -> c.expression = e.a;
            case BEND -> {
                c.bend = e.a / 4096.0; // -8192..8191: two semitones each way
                for (var v : voices) if (v.channel == e.channel) tune(v, c.bend);
            }
            default -> {
                for (var v : voices) if (v.channel == e.channel) off(e.channel, v.key);
            }
        }
    }

    private void off(int channel, int key) {
        for (var v : voices) {
            if (v.channel == channel && v.key == key && v.down) {
                v.down = false;
                for (var o : new Operator[] {v.modulator, v.carrier}) {
                    o.held = false;
                    o.rising = false;
                    o.decay = o.release;
                    o.sustain = 0;
                }
            }
        }
    }

    private void on(int channel, int key, int velocity) {
        boolean drum = channel == 9;
        if (drum && (key < 35 || key > 81)) return;
        var c = channels[channel];
        int instrument = drum ? 128 + key - 35 : c.program;
        int base = 8 + instrument * SIZE, flags = bank[base] & 255;
        double amplitude = velocity / 127.0 * c.volume / 127.0 * c.expression / 127.0;
        for (int i = 0; i < ((flags & 4) != 0 ? 2 : 1); i++) {
            var v = free();
            int at = base + 4 + i * 16;
            int offset = (short) (bank[at + 14] & 255 | bank[at + 15] << 8);
            int note = (flags & 1) != 0 ? bank[base + 3] & 255 : key + (drum ? 0 : offset);
            while (note < 0) note += 12;
            while (note > 127) note -= 12;
            v.channel = channel;
            v.key = key;
            v.down = true;
            v.age = ++age;
            // the second voice is slightly out of tune
            v.pitch = note + (i == 0 ? 0 : ((bank[base + 2] & 255) / 2 - 64) / 32.0);
            int connection = bank[at + 6] & 255, feedback = connection >> 1 & 7;
            v.additive = (connection & 1) != 0;
            v.feedback = feedback == 0 ? 0 : (float) (512 * Math.pow(2, feedback - 6));
            v.last = v.before = 0;
            start(v.modulator, at, v.additive ? (float) amplitude : 1);
            start(v.carrier, at + 7, (float) amplitude);
            tune(v, c.bend);
        }
    }

    private Voice free() {
        Voice best = null;
        for (var v : voices) {
            if (v.channel < 0) return v;
            // steal the oldest released voice; if all are held, the oldest
            if (best == null || (best.down && !v.down) || best.down == v.down && v.age < best.age) best = v;
        }
        return best;
    }

    // 6 bytes: tremolo/sustain/multiple, attack/decay, sustain/release, wave, scaling, level
    private void start(Operator o, int at, float amplitude) {
        int flags = bank[at] & 255, ad = bank[at + 1] & 255, sr = bank[at + 2] & 255;
        o.wave = WAVES[bank[at + 3] & 3];
        o.full = (float) Math.pow(10, -(bank[at + 5] & 63) * 0.75 / 20) * amplitude;
        o.scaling = SCALING[(bank[at + 4] & 255) >> 6];
        int attack = ad >> 4;
        o.attack = attack == 0 ? 0 : attack == 15 ? 1 : (float) (1 / (2.826 / (1 << attack - 1) * RATE));
        o.decay = fall(ad & 15);
        o.release = fall(sr & 15);
        o.sustain = (float) Math.pow(10, -(sr >> 4 == 15 ? 93 : (sr >> 4) * 3) / 20.0);
        o.held = (flags & 0x20) != 0;
        o.rising = attack > 0;
        o.env = 0;
        o.phase = 0;
        o.mult = flags & 15;
    }

    // per-sample factor to fall 96 dB in the time of the rate (39 s at rate 1, half per step)
    private static float fall(int rate) {
        return rate == 0 ? 1 : (float) Math.pow(10, -96.0 / 20 / (39.28 / (1 << rate - 1) * RATE));
    }

    private void tune(Voice v, double bend) {
        double hertz = 440 * Math.pow(2, (v.pitch + bend - 69) / 12);
        for (var o : new Operator[] {v.modulator, v.carrier}) {
            o.step = (int) (long) (hertz * MULTIPLE[o.mult] / RATE * 4294967296.0);
            o.level = o.full * (float) Math.pow(10, -o.scaling * Math.max(0, Math.log(hertz / 49) / Math.log(2)) / 20);
        }
    }

    private static boolean starts(byte[] b, String magic) {
        if (b.length < magic.length()) return false;
        for (int i = 0; i < magic.length(); i++) if (b[i] != (byte) magic.charAt(i)) return false;
        return true;
    }

    private static int number(byte[] b, int at, int bytes) {
        int v = 0;
        for (int i = 0; i < bytes; i++) v = v << 8 | b[at + i] & 255;
        return v;
    }

    private static void midi(byte[] b, List<Event> out) {
        int tracks = number(b, 10, 2), division = number(b, 12, 2);
        if (division <= 0 || division >= 0x8000) return; // SMPTE timing: Doom does not use it
        record Raw(long tick, int status, int a, int b) {}
        var raw = new ArrayList<Raw>();
        int at = 8 + number(b, 4, 4);
        for (int t = 0; t < tracks && at >= 0 && at + 8 <= b.length && raw.size() < EVENTS; t++) {
            int size = number(b, at + 4, 4), p = at + 8, stop = (int) Math.min(b.length, (long) p + Math.max(0, size));
            at = stop;
            long tick = 0;
            int status = 0;
            try {
                while (p < stop && raw.size() < EVENTS) {
                    long delta = 0;
                    for (int i = 0; i < 4; i++) {
                        delta = delta << 7 | b[p] & 127;
                        if (b[p++] >= 0) break;
                    }
                    tick += delta;
                    if (b[p] < 0) status = b[p++] & 255;
                    if (status == 0xFF || status == 0xF0 || status == 0xF7) {
                        int type = status == 0xFF ? b[p++] & 255 : -1, length = 0;
                        for (int i = 0; i < 4; i++) {
                            length = length << 7 | b[p] & 127;
                            if (b[p++] >= 0) break;
                        }
                        // the end of the track also marks the length of the song
                        if (type == 0x51 && length == 3) raw.add(new Raw(tick, 0xFF, number(b, p, 3), 0));
                        if (type == 0x2F) raw.add(new Raw(tick, 0, 0, 0));
                        p += length;
                        status = 0;
                    } else if (status >= 0x80) {
                        int kind = status >> 4;
                        int a = b[p++] & 127, second = kind == 0xC || kind == 0xD ? 0 : b[p++] & 127;
                        raw.add(new Raw(tick, status, a, second));
                    } else {
                        break; // no previous status: broken track
                    }
                }
            } catch (IndexOutOfBoundsException e) {
                // track cut short
            }
        }
        raw.sort(Comparator.comparingLong(Raw::tick));
        double samples = 0, perTick = 500_000.0 * RATE / 1_000_000 / division;
        long last = 0;
        for (var r : raw) {
            samples += (r.tick - last) * perTick;
            last = r.tick;
            long when = (long) Math.min(samples, 3600.0 * RATE);
            int channel = r.status & 15;
            if (r.status == 0xFF) {
                perTick = (double) Math.max(1, r.a) * RATE / 1_000_000 / division;
                continue;
            }
            switch (r.status >> 4) {
                case 0x8 -> out.add(new Event(when, OFF, channel, r.a, 0));
                case 0x9 -> out.add(new Event(when, r.b == 0 ? OFF : ON, channel, r.a, r.b));
                case 0xB -> controller(out, when, channel, r.a, r.b);
                case 0xC -> out.add(new Event(when, PROGRAM, channel, r.a, 0));
                case 0xE -> out.add(new Event(when, BEND, channel, (r.a | r.b << 7) - 8192, 0));
                case 0 -> out.add(new Event(when, OFF, 0, -1, 0)); // end of the track: only the time mark
                default -> {}
            }
        }
    }

    private static void controller(List<Event> out, long when, int channel, int number, int value) {
        if (number == 7) out.add(new Event(when, VOLUME, channel, value, 0));
        else if (number == 11) out.add(new Event(when, EXPRESSION, channel, value, 0));
        else if (number == 120 || number == 123) out.add(new Event(when, ALL_OFF, channel, 0, 0));
    }

    private static void mus(byte[] b, List<Event> out) {
        int p = b[6] & 255 | (b[7] & 255) << 8;
        long tick = 0;
        var velocity = new int[16];
        Arrays.fill(velocity, 127);
        while (out.size() < EVENTS) {
            int head = b[p++] & 255, kind = head >> 4 & 7, channel = head & 15;
            channel = channel == 15 ? 9 : channel == 9 ? 15 : channel; // percussion is on 15 in MUS
            long when = Math.min(tick * RATE / 140, 3600L * RATE);
            switch (kind) {
                case 0 -> out.add(new Event(when, OFF, channel, b[p++] & 127, 0));
                case 1 -> {
                    int key = b[p++] & 255;
                    if (key > 127) velocity[channel] = b[p++] & 127;
                    out.add(new Event(when, velocity[channel] == 0 ? OFF : ON, channel, key & 127, velocity[channel]));
                }
                case 2 -> out.add(new Event(when, BEND, channel, ((b[p++] & 255) - 128) * 64, 0));
                case 3 -> {
                    int number = b[p++] & 127; // 10 mutes the channel, 11 releases the notes
                    if (number == 10 || number == 11) out.add(new Event(when, ALL_OFF, channel, 0, 0));
                }
                case 4 -> {
                    int number = b[p++] & 127, value = b[p++] & 127;
                    if (number == 0) out.add(new Event(when, PROGRAM, channel, value, 0));
                    else if (number == 3) out.add(new Event(when, VOLUME, channel, value, 0));
                    else if (number == 5) out.add(new Event(when, EXPRESSION, channel, value, 0));
                }
                case 6 -> {
                    out.add(new Event(when, OFF, 0, -1, 0));
                    return;
                }
                default -> {}
            }
            if ((head & 128) != 0) {
                long delay = 0;
                int c;
                do {
                    c = b[p++] & 255;
                    delay = Math.min(delay << 7 | c & 127, 1 << 24);
                } while (c > 127);
                tick += delay;
            }
        }
    }
}
