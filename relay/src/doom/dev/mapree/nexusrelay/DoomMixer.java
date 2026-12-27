package dev.mapree.nexusrelay;

/** Mixes the Doom sound effects and music into mono PCM u8 at 48 kHz, paced by the clock. Not thread-safe: DoomHost is the user. */
final class DoomMixer {
    private static final int RATE = 48000, CHANNELS = 16, MOST = RATE / 4;

    private static final class Voice {
        byte[] data;
        double at, step;
        int volume;
        long until;
    }

    private final Voice[] voices = new Voice[CHANNELS];
    private long mixed; // mixed up to here; 0: silence
    final DoomMusic music = new DoomMusic();
    boolean muted; // the music, by the player's key

    void start(int channel, byte[] lump, int volume) {
        stop(channel);
        if (channel < 0 || channel >= CHANNELS || lump.length < 40 || lump[0] != 3 || lump[1] != 0) return;
        int rate = lump[2] & 255 | (lump[3] & 255) << 8;
        int declared = lump[4] & 255 | (lump[5] & 255) << 8 | (lump[6] & 255) << 16 | (lump[7] & 255) << 24;
        int samples = Math.min(declared, lump.length - 8) - 32; // 16 bytes of slack at each end
        if (rate == 0 || samples <= 0) return;
        var v = new Voice();
        v.data = new byte[samples];
        System.arraycopy(lump, 24, v.data, 0, samples);
        v.step = (double) rate / RATE;
        v.volume = volume;
        v.until = System.nanoTime() + samples * 1_000_000_000L / rate;
        voices[channel] = v;
    }

    void stop(int channel) {
        if (channel >= 0 && channel < CHANNELS) voices[channel] = null;
    }

    boolean playing(int channel) {
        return channel >= 0 && channel < CHANNELS && voices[channel] != null && System.nanoTime() < voices[channel].until;
    }

    void volume(int channel, int volume) {
        if (channel >= 0 && channel < CHANNELS && voices[channel] != null) voices[channel].volume = volume;
    }

    /** the sound since the last call (at most 250 ms); empty in silence; size a multiple of 8 */
    byte[] take() {
        long now = System.nanoTime();
        boolean tune = !muted && music.active(), any = tune;
        for (var v : voices) any |= v != null;
        if (!any) {
            mixed = 0;
            return new byte[0];
        }
        // start of the sound: a bit at once, more with music so the speaker does not stutter
        if (mixed == 0) mixed = now - (tune ? 150_000_000 : 50_000_000);
        int n = (int) Math.min(MOST, (now - mixed) * RATE / 1_000_000_000) & ~7;
        mixed = Math.max(now - MOST * 1_000_000_000L / RATE, mixed + n * 1_000_000_000L / RATE);
        int[] sum = new int[n];
        if (tune) music.render(sum, n);
        for (int c = 0; c < CHANNELS; c++) {
            var v = voices[c];
            if (v == null) continue;
            for (int i = 0; i < n && v.at < v.data.length; i++, v.at += v.step) {
                sum[i] += ((v.data[(int) v.at] & 255) - 128) * v.volume / 127;
            }
            if (v.at >= v.data.length) voices[c] = null;
        }
        var out = new byte[n];
        for (int i = 0; i < n; i++) out[i] = (byte) (128 + Math.max(-128, Math.min(127, sum[i])));
        return out;
    }
}
