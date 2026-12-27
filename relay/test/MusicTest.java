package dev.mapree.nexusrelay;

import java.io.ByteArrayOutputStream;

import static dev.mapree.nexusrelay.RelayTest.check;

/** A musica: MIDI e MUS tocados pelos instrumentos GENMIDI, com um banco de mentira (senoide pura). */
final class MusicTest {
    static final int RATE = 48000;

    static void all() throws Exception {
        pitch();
        ends();
        percussion();
        scaled();
        controls();
        hostile();
        host();
    }

    /** OPL_II: 175 instrumentos; todos senoide pura no portador, o modulador mudo */
    static byte[] bank() {
        var b = new byte[8 + 175 * 36];
        System.arraycopy("#OPL_II#".getBytes(), 0, b, 0, 8);
        for (int i = 0; i < 175; i++) {
            int at = 8 + i * 36;
            if (i >= 128) {
                b[at] = 1; // afinacao fixa
                b[at + 3] = (byte) (i == 129 ? 81 : 57); // o bumbo de mentira soa em La5, o resto em La3
            }
            int v = at + 4;
            b[v + 5] = 63; // modulador no minimo
            b[v + 7] = 0x21; // portador: sustenta, multiplica por 1
            b[v + 8] = (byte) 0xF0; // ataque imediato, sem decaimento
            b[v + 9] = 0x0F; // soltura rapida
        }
        return b;
    }

    static void var(ByteArrayOutputStream out, int v) {
        if (v >= 128) out.write(v >> 7 | 128);
        out.write(v & 127);
    }

    /** uma trilha, 96 marcas por seminima (120 bpm: 192 marcas por segundo); eventos: delta, status, dados... */
    static byte[] midi(int[]... events) {
        var track = new ByteArrayOutputStream();
        for (var e : events) {
            var(track, e[0]);
            for (int i = 1; i < e.length; i++) track.write(e[i]);
        }
        track.writeBytes(new byte[] {0, (byte) 0xFF, 0x2F, 0});
        var out = new ByteArrayOutputStream();
        out.writeBytes("MThd".getBytes());
        out.writeBytes(new byte[] {0, 0, 0, 6, 0, 0, 0, 1, 0, 96});
        out.writeBytes("MTrk".getBytes());
        out.writeBytes(new byte[] {0, 0, 0, (byte) track.size()});
        out.writeBytes(track.toByteArray());
        return out.toByteArray();
    }

    static byte[] note(int channel, int key, int ticks) {
        return midi(new int[] {0, 0x90 | channel, key, 127}, new int[] {ticks, 0x80 | channel, key, 0});
    }

    static DoomMusic playing(byte[] song, boolean loop) {
        var m = new DoomMusic();
        m.bank(bank());
        m.volume(127);
        m.song(song);
        m.play(loop);
        return m;
    }

    static int[] render(DoomMusic m, double seconds) {
        var out = new int[(int) (seconds * RATE)];
        m.render(out, out.length);
        return out;
    }

    static int loudest(int[] s) {
        int most = 0;
        for (var v : s) most = Math.max(most, Math.abs(v));
        return most;
    }

    /** frequencia pelos cruzamentos de zero para cima */
    static double hertz(int[] s) {
        int up = 0, first = -1, last = 0;
        for (int i = 1; i < s.length; i++) {
            if (s[i - 1] < 0 && s[i] >= 0) {
                if (first < 0) first = i;
                else up++;
                last = i;
            }
        }
        return up == 0 ? 0 : up * (double) RATE / (last - first);
    }

    static void pitch() {
        var a = render(playing(note(0, 69, 192), false), 0.5);
        check(Math.abs(hertz(a) - 440) < 3, "La4: " + hertz(a));
        check(loudest(a) > 15 && loudest(a) < 128, "volume de uma voz: " + loudest(a));
        var high = render(playing(note(0, 81, 192), false), 0.5);
        check(Math.abs(hertz(high) - 880) < 6, "La5: " + hertz(high));
        // o mesmo em MUS (140 marcas por segundo): toca La4 (volume 127) e solta depois de 140
        var mus = new byte[] {'M', 'U', 'S', 26, 9, 0, 16, 0, 1, 0, 0, 0, 0, 0, 0, 0,
                (byte) 0x90, (byte) (69 | 128), 127, (byte) 0x81, 12, 0x00, 69, 0x60};
        var m = playing(mus, false);
        var first = render(m, 0.5);
        check(Math.abs(hertz(first) - 440) < 3, "La4 em MUS: " + hertz(first));
        check(loudest(render(m, 0.4)) > 15, "o MUS parou antes de 1 s");
        render(m, 0.3);
        check(loudest(render(m, 0.2)) == 0 && !m.active(), "o MUS nao parou");
    }

    static void ends() {
        var once = playing(note(0, 69, 38), false); // 0,2 s
        render(once, 0.5);
        check(loudest(render(once, 0.2)) == 0 && !once.active(), "nota solta continua");
        var loop = playing(note(0, 69, 38), true);
        render(loop, 0.5);
        check(loudest(render(loop, 0.2)) > 15 && loop.active(), "nao repetiu");
        var empty = playing(midi(), true); // musica sem duracao nao pode prender o processo
        render(empty, 0.1);
        check(!empty.active(), "laco vazio");
    }

    static void percussion() {
        var kick = render(playing(note(9, 36, 192), false), 0.5); // 36 -> instrumento 129
        check(Math.abs(hertz(kick) - 880) < 6, "percussao: " + hertz(kick));
    }

    /** KSL: o instrumento 1 perde 6 dB por oitava (no chip, La4 perde uns 19 dB e La2 uns 7) */
    static void scaled() {
        var b = bank();
        b[8 + 36 + 4 + 11] = (byte) 0xC0;
        int low = 0, high = 0;
        for (int key : new int[] {45, 69}) {
            var m = new DoomMusic();
            m.bank(b);
            m.volume(127);
            m.song(midi(new int[] {0, 0xC0, 1}, new int[] {0, 0x90, key, 127}, new int[] {192, 0x80, key, 0}));
            m.play(false);
            int most = loudest(render(m, 0.3));
            if (key == 45) low = most;
            else high = most;
        }
        check(high > 0 && low > 3 * high, "KSL: grave " + low + ", agudo " + high);
    }

    static void controls() {
        var m = playing(note(0, 69, 960), false);
        render(m, 0.1);
        m.pause(true);
        check(!m.active() && loudest(render(m, 0.1)) == 0, "pausa");
        m.pause(false);
        check(m.active() && loudest(render(m, 0.1)) > 15, "voltar da pausa");
        int full = loudest(render(m, 0.1));
        m.volume(32);
        int low = loudest(render(m, 0.1));
        check(low > 0 && low < full / 2, "volume " + full + " " + low);
        m.volume(0);
        check(!m.active(), "volume zero");
        m.volume(127);
        m.stop();
        check(!m.active() && loudest(render(m, 0.1)) == 0, "parar");
        var silent = new DoomMusic(); // WAD sem GENMIDI: fica mudo
        silent.song(note(0, 69, 96));
        silent.play(true);
        check(!silent.active() && loudest(render(silent, 0.1)) == 0, "sem banco");
    }

    static void hostile() {
        var good = note(0, 69, 96);
        var random = new java.util.Random(1);
        for (int i = 0; i < 400; i++) {
            var bad = java.util.Arrays.copyOf(good, 1 + random.nextInt(good.length + 20));
            for (int k = 0; k < 6; k++) bad[random.nextInt(bad.length)] = (byte) random.nextInt();
            if (i % 2 == 0 && bad.length > 4) System.arraycopy("MUS\u001a".getBytes(), 0, bad, 0, 4);
            render(playing(bad, true), 0.01);
        }
        var m = new DoomMusic();
        m.bank(new byte[100]);
        m.song(null == null ? new byte[0] : good);
        m.play(true);
        render(m, 0.01);
        render(playing(midi(new int[] {0, 0x90, 250, 127}, new int[] {0, 0xC0, 200}, new int[] {0, 0x99, 1, 127},
                new int[] {96, 0x80, 250, 0}), false), 0.1);
    }

    /** no host: a musica sai no som do quadro, e a tecla M (109) desliga e religa sem chegar ao jogo */
    static void host() throws Exception {
        var host = new DoomHost();
        host.frame(DoomTest.screen(DoomTest.RED, DoomTest.BLUE), DoomTest.PAL);
        var v = new DoomTest.View(16, 8);
        host.musicBank(bank());
        host.musicVolume(127);
        host.musicSong(note(0, 69, 1920));
        host.musicPlay(true);
        Thread.sleep(60);
        int first = DoomTest.decode(host.handle("/f?s=16x8"), v).sound.length;
        check(first >= 6 * 100, "musica no quadro: " + first + " bytes");
        host.handle("/k?t=109&q=1");
        check(host.key() == -1, "a tecla M chegou ao jogo");
        DoomTest.decode(host.handle("/f?s=16x8"), v);
        check(DoomTest.decode(host.handle("/f?s=16x8"), v).sound.length == 0, "M nao desligou");
        host.handle("/k?t=&q=2");
        host.handle("/k?t=109&q=3");
        Thread.sleep(60);
        check(DoomTest.decode(host.handle("/f?s=16x8"), v).sound.length > 0, "M nao religou");
        check(host.key() == -1, "soltar M chegou ao jogo");
    }
}
