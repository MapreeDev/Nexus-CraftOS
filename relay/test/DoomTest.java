package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.TimeUnit;

import static dev.mapree.nexusrelay.RelayTest.check;

/** The Doom process side without Doom: the test plays the game's part. */
final class DoomTest {
    static final int RED = 1, BLUE = 2, GREEN = 3;
    static final byte[] PAL = palette();

    public static void main(String[] args) throws Exception {
        frames();
        colors();
        keys();
        sound();
        MusicTest.all();
        small();
        refusals();
        pipe();
        sessions(Path.of(args[0]));
        saveFiles();
        saves(Path.of(args[0]));
        lua(Path.of(args[0]));
        System.out.println("doom OK");
        System.exit(0);
    }

    static byte[] palette() {
        var p = new byte[1024]; // BGRA, as Doom delivers it
        p[RED * 4 + 2] = (byte) 200;
        p[BLUE * 4] = (byte) 200;
        p[GREEN * 4 + 1] = (byte) 200;
        return p;
    }

    /** left half one color, right half another */
    static byte[] screen(int left, int right) {
        var s = new byte[320 * 200];
        for (int i = 0; i < s.length; i++) s[i] = (byte) (i % 320 < 160 ? left : right);
        return s;
    }

    /** a decoded frame, as the Lua side does */
    static final class View {
        final int w, h;
        final byte[][] text, fg, bg;
        int[] palette;
        int rows;

        View(int w, int h) {
            this.w = w;
            this.h = h;
            text = new byte[h][w];
            fg = new byte[h][w];
            bg = new byte[h][w];
        }

        /** color (0xRRGGBB) of the top-left dot of the cell */
        int dot(int x, int y) {
            boolean on = ((text[y][x] & 255) - 128 & 1) != 0;
            return palette[Character.digit((on ? fg : bg)[y][x], 16)];
        }
    }

    static final class Answer {
        long seq;
        byte[] sound;
        String text;
    }

    static Answer decode(Reply r, View... views) throws IOException {
        check(r.status() == 200, "status " + r.status() + " " + new String(r.body()));
        var in = new DataInputStream(new ByteArrayInputStream(r.body()));
        var head = new StringBuilder();
        for (int c = in.read(); c != '\n'; c = in.read()) head.append((char) c);
        var h = head.toString().split(" ");
        var a = new Answer();
        a.seq = Long.parseLong(h[0]);
        a.sound = in.readNBytes(Integer.parseInt(h[1]));
        a.text = h.length > 2 ? new String(in.readNBytes(Integer.parseInt(h[2])), StandardCharsets.ISO_8859_1) : null;
        for (var v : views) {
            if (in.readUnsignedByte() == 1) {
                v.palette = new int[16];
                for (int i = 0; i < 16; i++) v.palette[i] = in.readUnsignedByte() << 16 | in.readUnsignedByte() << 8 | in.readUnsignedByte();
            }
            v.rows = in.readUnsignedByte();
            for (int i = 0; i < v.rows; i++) {
                int y = in.readUnsignedByte(), x = in.readUnsignedByte(), n = in.readUnsignedByte();
                in.readFully(v.text[y], x, n);
                in.readFully(v.fg[y], x, n);
                in.readFully(v.bg[y], x, n);
            }
        }
        check(in.read() == -1, "reply has leftovers");
        return a;
    }

    static boolean near(int rgb, int r, int g, int b) {
        return Math.abs((rgb >> 16) - r) < 24 && Math.abs((rgb >> 8 & 255) - g) < 24 && Math.abs((rgb & 255) - b) < 24;
    }

    static void frames() throws Exception {
        var host = new DoomHost();
        host.frame(screen(RED, BLUE), PAL);
        View a = new View(40, 20), b = new View(16, 8);
        decode(host.handle("/f?s=40x20,16x8"), a, b);
        check(a.rows == 20 && b.rows == 8 && a.palette != null, "first full frame: " + a.rows);
        check(near(a.dot(0, 0), 200, 0, 0) && near(a.dot(39, 19), 0, 0, 200), "colors " + Integer.toHexString(a.dot(0, 0)));
        check(near(b.dot(0, 7), 200, 0, 0) && near(b.dot(15, 0), 0, 0, 200), "second size");

        // idle: waits about 1 s and comes back with no rows at all
        a.palette = null;
        host.frame(screen(RED, BLUE), PAL);
        long t = System.nanoTime();
        decode(host.handle("/f?s=40x20,16x8"), a, b);
        check(a.rows == 0 && b.rows == 0 && a.palette == null, "sent what did not change: " + a.rows);
        check((System.nanoTime() - t) / 1_000_000 > 500, "answered idle too early");

        // only the part that changed
        var s = screen(RED, BLUE);
        Arrays.fill(s, 320 * 100 + 250, 320 * 100 + 320, (byte) RED);
        Arrays.fill(s, 320 * 101 + 250, 320 * 101 + 320, (byte) RED);
        host.frame(s, PAL);
        var r = host.handle("/f?s=40x20,16x8");
        decode(r, a, b);
        check(a.rows > 0 && a.rows <= 2 && r.body().length < 200, "difference: " + a.rows + " rows, " + r.body().length + " bytes");

        // f=1 sends everything again (the computer lost a reply or changed screen)
        a.palette = null;
        decode(host.handle("/f?s=40x20,16x8&f=1"), a, b);
        check(a.rows == 20 && a.palette != null, "f=1");

        // Doom's palette changed (damage, item): the 16 colors follow at once
        var red = PAL.clone();
        red[BLUE * 4] = 0;
        red[BLUE * 4 + 1] = (byte) 200;
        host.frame(screen(RED, BLUE), red);
        decode(host.handle("/f?s=40x20,16x8"), a, b);
        check(near(a.dot(39, 19), 0, 200, 0), "new palette " + Integer.toHexString(a.dot(39, 19)));
    }

    /** many reds and a small green detail: the green gets its own color, and the black of the bars exists */
    static void colors() throws Exception {
        var pal = new byte[1024];
        for (int i = 0; i < 200; i++) pal[i * 4 + 2] = (byte) (55 + i);
        pal[200 * 4 + 1] = (byte) 180;
        var s = new byte[320 * 200];
        for (int i = 0; i < s.length; i++) s[i] = (byte) (i % 320 * 200 / 320);
        for (int y = 96; y < 112; y++) Arrays.fill(s, y * 320 + 152, y * 320 + 168, (byte) 200);
        var host = new DoomHost();
        host.frame(s, pal);
        var v = new View(40, 20);
        decode(host.handle("/f?s=40x20&f=1"), v);
        check(v.palette[15] == 0, "the last color is not black: " + Integer.toHexString(v.palette[15]));
        check(near(v.dot(19, 10), 0, 180, 0) || near(v.dot(20, 10), 0, 180, 0), "the detail vanished: " + Integer.toHexString(v.dot(19, 10)));
    }

    static void keys() throws Exception {
        var host = new DoomHost();
        check(host.key() == -1, "no key");
        check(host.handle("/k?t=173,163&q=1").status() == 200, "k");
        check(host.key() == (1 << 8 | 173) && host.key() == (1 << 8 | 163) && host.key() == -1, "pressed");
        host.frame(screen(RED, BLUE), PAL);
        host.handle("/k?t=163&q=2");
        check(host.key() == 173 && host.key() == -1, "released one");
        host.handle("/k?t=&q=1"); // late request: ignored
        check(host.key() == -1, "old request counted");
        host.handle("/k?t=&q=3");
        check(host.key() == 163, "released all");

        // short tap: the game sees the key pressed for at least one frame
        host.handle("/k?t=32&q=4");
        host.handle("/k?t=&q=5");
        check(host.key() == (1 << 8 | 32) && host.key() == -1, "released in the same frame");
        host.frame(screen(RED, BLUE), PAL);
        check(host.key() == 32, "never released");

        // keys also travel with the frame request
        host.handle("/f?s=16x8&t=13&q=6");
        check(host.key() == (1 << 8 | 13), "keys on /f");
    }

    /** DMX lump: 3, rate, samples; 16 bytes of slack at each end */
    static byte[] lump(int samples) {
        var d = new byte[8 + 32 + samples];
        d[0] = 3;
        d[2] = 0x11;
        d[3] = 0x2b; // 11025 Hz
        int n = samples + 32;
        for (int i = 0; i < 4; i++) d[4 + i] = (byte) (n >> 8 * i);
        for (int i = 0; i < samples; i++) d[24 + i] = (byte) (i / 8 % 2 == 0 ? 220 : 36);
        return d;
    }

    static void sound() throws Exception {
        var host = new DoomHost();
        host.frame(screen(RED, BLUE), PAL);
        var v = new View(16, 8);
        check(decode(host.handle("/f?s=16x8"), v).sound.length == 0, "sound in silence");
        host.soundStart(0, lump(1102), 127, 128); // 100 ms
        check(host.soundPlaying(0) && !host.soundPlaying(1), "playing");
        Thread.sleep(60);
        var first = decode(host.handle("/f?s=16x8"), v).sound;
        check(first.length >= 6 * 40 && first.length <= 6 * 100, "60 ms of sound in DFPWM: " + first.length);
        Thread.sleep(80);
        check(!host.soundPlaying(0), "never ends");
        host.soundStart(1, lump(11025), 127, 128);
        host.soundStop(1);
        check(!host.soundPlaying(1), "stop");
        host.soundStart(2, new byte[] {1, 2, 3}, 127, 128); // broken lump: silent, without crashing
        check(!host.soundPlaying(2), "short lump");
    }

    /**
     * Small screen (size with "t"): in the game the picture comes out without the status bar (the bottom 32 rows), the
     * status and the menu go as text, and the last free color is white for writing.
     */
    static void small() throws Exception {
        var host = new DoomHost();
        var s = screen(RED, RED);
        Arrays.fill(s, 320 * 168, s.length, (byte) GREEN);
        host.frame(s, PAL);
        var v = new View(32, 10);
        host.status("\n".getBytes(StandardCharsets.ISO_8859_1)); // title screen: no status bar
        var a = decode(host.handle("/f?s=32x10t&f=1"), v);
        check(near(v.dot(0, 9), 0, 200, 0) && a.text.equals("\n"), "full title: " + Integer.toHexString(v.dot(0, 9)));
        check(v.palette[14] == 0xffffff && v.palette[15] == 0, "white and black for the text: " + Integer.toHexString(v.palette[14]));
        host.status("75 20 40\n".getBytes(StandardCharsets.ISO_8859_1));
        a = decode(host.handle("/f?s=32x10t"), v);
        check(a.text.equals("Health 75%  Armor 20%  Ammo 40\n"), a.text);
        check(near(v.dot(0, 9), 200, 0, 0) && v.rows > 0, "without the bar: " + Integer.toHexString(v.dot(0, 9)));
        // status changes: does not redraw everything
        host.status("70 0 -1\n".getBytes(StandardCharsets.ISO_8859_1));
        a = decode(host.handle("/f?s=32x10t"), v);
        check(a.text.equals("Health 70%  Armor 0%  Ammo -\n") && v.rows == 0, a.text + v.rows);
        // the menu: graphic names become words; what changes under the text is sent again
        host.status("70 0 -1\n*M_NGAME\n M_OPTION\n E1M1_\n empty slot\n".getBytes(StandardCharsets.ISO_8859_1));
        a = decode(host.handle("/f?s=32x10t"), v);
        check(a.text.endsWith("\n*New Game\n Options\n E1M1_\n (empty)\n") && v.rows == 10, a.text + v.rows);
        // at the large size nothing changes: no text and with the bar
        var big = new View(32, 10);
        a = decode(host.handle("/f?s=32x10&f=1"), big);
        check(a.text == null && near(big.dot(0, 9), 0, 200, 0), "large screen");
    }

    static void refusals() throws Exception {
        var host = new DoomHost();
        host.frame(screen(RED, BLUE), PAL);
        for (var bad : new String[] {"/f", "/f?s=", "/f?s=165x20", "/f?s=20x82", "/f?s=7x5", "/f?s=20x2", "/f?s=20x10,20x10,20x10,20x10",
                "/f?s=axb", "/k?t=0&q=1", "/k?t=256&q=1", "/k?t=a&q=1", "/k?t=1&q=x", "/k?t=1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17&q=1"}) {
            check(host.handle(bad).status() == 400, "accepted " + bad);
        }
        check(host.handle("/other").status() == 404, "404");
        host.end("[doom_game_closed] the game closed");
        var r = host.handle("/f?s=16x8");
        check(r.status() == 410 && new String(r.body()).equals("[doom_game_closed] the game closed"), "end: " + r.status());
    }

    /** the same pipe as Child: "id path" -> "id status size" + bytes; closing the input ends it */
    static void pipe() throws Exception {
        var host = new DoomHost();
        host.frame(screen(RED, BLUE), PAL);
        var out = new ByteArrayOutputStream();
        var in = new PipedInputStream();
        var w = new PipedOutputStream(in);
        var t = new Thread(() -> {
            try {
                host.pipe(in, new PrintStream(out));
            } catch (IOException e) {
                throw new UncheckedIOException(e);
            }
        });
        t.start();
        w.write("7 /ok\n".getBytes(StandardCharsets.UTF_8));
        w.flush();
        for (int i = 0; i < 100 && out.size() == 0; i++) Thread.sleep(10);
        w.close();
        t.join(2000);
        check(!t.isAlive() && out.toString().equals("7 200 2\nok"), "pipe: " + out);
    }

    /** the real src/nexus/doom.lua against the relay over HTTP, with the fake Doom */
    static void lua(Path jar) throws Exception {
        if (!new java.io.File("/usr/bin/luajit").canExecute()) {
            System.out.println("end-to-end Doom: no luajit, skipped");
            return;
        }
        var wad = Files.writeString(Files.createTempFile("jogo", ".wad"), "bom");
        try (var doom = new Doom(new DoomConfig(true, jar.toString(), wad.toString(), 2, 96), l -> {
        })) {
            var server = new Relay(WebTest.net()).serve(new java.net.InetSocketAddress("127.0.0.1", 0));
            server.createContext("/doom/", doom::control);
            try {
                var p = new ProcessBuilder("/usr/bin/luajit", "test/doom_e2e.lua", "http://127.0.0.1:" + server.getAddress().getPort())
                        .directory(Path.of("..").toFile()).inheritIO().start();
                boolean done = p.waitFor(40, TimeUnit.SECONDS);
                if (!done) p.destroyForcibly();
                check(done && p.exitValue() == 0, "end-to-end Doom");
                for (int i = 0; i < 100 && !doom.processes().isEmpty(); i++) Thread.sleep(20);
                check(doom.processes().isEmpty(), "the match stayed open after exit");
            } finally {
                server.stop(0);
                ((java.util.concurrent.ExecutorService) server.getExecutor()).shutdown();
                Files.delete(wad);
            }
        }
    }

    /** only the 6 save games from the menu, up to 1 MiB each, saved whole or not at all; no other name goes in or out */
    static void saveFiles() throws Exception {
        var dir = Files.createTempDirectory("saves");
        Path store = dir.resolve("disk"), home = Files.createDirectories(dir.resolve("home/.savegame"));
        var saves = new DoomSaves(store, home.getParent());
        saves.sync();
        check(!Files.exists(store), "created a folder with nothing to keep");
        Files.writeString(home.resolve("doomsav0.dsg"), "um");
        Files.writeString(home.resolve("doomsav5.dsg"), "cinco");
        Files.writeString(home.resolve("doomsav6.dsg"), "fora do menu");
        Files.writeString(home.resolve("temp.dsg"), "pela metade");
        Files.write(home.resolve("doomsav1.dsg"), new byte[(1 << 20) + 1]);
        Files.createSymbolicLink(home.resolve("doomsav2.dsg"), Path.of("/etc/hostname"));
        saves.sync();
        check(list(store).equals(List.of("doomsav0.dsg", "doomsav5.dsg")), "kept " + list(store));
        Files.writeString(home.resolve("doomsav0.dsg"), "um de novo");
        saves.sync();
        check(Files.readString(store.resolve("doomsav0.dsg")).equals("um de novo"), "did not update");

        var other = Files.createDirectories(dir.resolve("home2"));
        Files.writeString(store.resolve("strange.txt"), "x");
        var again = new DoomSaves(store, other);
        again.restore();
        check(list(other.resolve(".savegame")).equals(List.of("doomsav0.dsg", "doomsav5.dsg")), "restored " + list(other.resolve(".savegame")));
        // what was only restored is not written over what another match saved later
        Files.writeString(store.resolve("doomsav0.dsg"), "mais novo");
        again.sync();
        check(Files.readString(store.resolve("doomsav0.dsg")).equals("mais novo"), "overwrote the newer save game");
    }

    static List<String> list(Path dir) throws IOException {
        try (var files = Files.list(dir)) {
            return files.map(p -> p.getFileName().toString()).sorted().toList();
        }
    }

    /** saves (13) and says whether there is a save game (left blue); the id comes from the mod, never from the client over HTTP */
    static void saves(Path jar) throws Exception {
        var dir = Files.createTempDirectory("doomsaves");
        var wad = Files.writeString(dir.resolve("game.wad"), "bom");
        var config = new DoomConfig(true, jar.toString(), wad.toString(), 2, 96);
        var store = dir.resolve("saves");
        try (var doom = new Doom(config, l -> {
        }, 15_000, store)) {
            check(!playSave(doom, 7, true), "started with a save game");
        }
        check(Files.isRegularFile(store.resolve("game/7/doomsav0.dsg")), "did not keep: " + store);
        try (var doom = new Doom(config, l -> {
        }, 15_000, store)) { // server restarted
            check(playSave(doom, 7, false), "the save game did not come back");
            check(!playSave(doom, 8, false), "another computer saw the save game");
        }
        // over HTTP (without the mod) the id is what the computer declares: nothing is kept or read
        try (var doom = new Doom(config, l -> {
        }, 15_000, store)) {
            var server = new Relay(WebTest.net()).serve(new java.net.InetSocketAddress("127.0.0.1", 0));
            server.createContext("/doom/", doom::control);
            try {
                var base = "http://127.0.0.1:" + server.getAddress().getPort() + "/doom/";
                var key = get(base + "open?id=7");
                check(key.matches("[0-9a-f]{32}"), key);
                check(!get(base + "f?k=" + key + "&s=16x8&f=1&id=7").isEmpty(), "frame");
                var v = new View(16, 8);
                decode(ask(doom, 7, "/doom/f?k=" + key + "&s=16x8&f=1"), v);
                check(near(v.dot(0, 0), 200, 0, 0), "HTTP read the save game of computer 7");
            } finally {
                server.stop(0);
                ((java.util.concurrent.ExecutorService) server.getExecutor()).shutdown();
            }
        }
        // cap of computers with a save game kept
        for (int i = 100; i < 100 + 127; i++) Files.createDirectories(store.resolve("game/" + i));
        var log = new ArrayList<String>();
        try (var doom = new Doom(config, log::add, 15_000, store)) {
            playSave(doom, 9, true);
            check(!Files.exists(store.resolve("game/9")), "went past the cap");
            check(log.stream().anyMatch(l -> l.contains("saved game")), "did not warn: " + log);
            check(playSave(doom, 7, false), "whoever already had one keeps it");
        }
    }

    static String get(String url) throws Exception {
        var request = java.net.http.HttpRequest.newBuilder(java.net.URI.create(url)).timeout(java.time.Duration.ofSeconds(10)).build();
        return java.net.http.HttpClient.newHttpClient().send(request, java.net.http.HttpResponse.BodyHandlers.ofString()).body();
    }

    /** opens, checks for a save game, saves if asked, and closes, waiting for the process to exit */
    static boolean playSave(Doom doom, long computer, boolean save) throws Exception {
        var key = text(ask(doom, computer, "/doom/open"));
        var process = doom.processes().get(doom.processes().size() - 1);
        var v = new View(16, 8);
        decode(ask(doom, computer, "/doom/f?k=" + key + "&s=16x8&f=1"), v);
        boolean saved = near(v.dot(0, 0), 0, 0, 200);
        if (save) {
            ask(doom, computer, "/doom/k?k=" + key + "&t=13&q=1");
            Thread.sleep(200);
        }
        ask(doom, computer, "/doom/close?k=" + key);
        for (int i = 0; i < 200 && process.running(); i++) Thread.sleep(20);
        check(!process.running(), "the process did not exit");
        return saved;
    }

    static Reply ask(Doom doom, long computer, String target) throws Exception {
        return doom.handle(computer, target).get(20, TimeUnit.SECONDS);
    }

    static String text(Reply r) {
        return new String(r.body(), StandardCharsets.UTF_8);
    }

    static void refused(DoomConfig config, int status, String part) throws Exception {
        try (var doom = new Doom(config, l -> {
        })) {
            var r = ask(doom, 1, "/doom/open");
            check(r.status() == status && text(r).contains(part) && !text(r).contains("\n"), r.status() + " " + text(r));
        }
    }

    /** the relay side: config, one process per computer, cap, session owner and cleanup */
    static void sessions(Path jar) throws Exception {
        var dir = Files.createTempDirectory("doomtest");
        var wad = Files.writeString(dir.resolve("game.wad"), "bom");
        var bad = Files.writeString(dir.resolve("ruim.wad"), "ruim");

        var file = dir.resolve("nexus-relay.properties");
        check(!DoomConfig.load(file).enabled(), "on without a file");
        Files.writeString(file, "doom.jar=/a.jar\ndoom.wad=/b.wad\n");
        check(!DoomConfig.load(file).enabled(), "on without doom.enabled");
        Files.writeString(file, "doom.enabled=true\ndoom.jar= /a.jar \ndoom.wad=/b.wad\ndoom.sessions=3\n");
        var loaded = DoomConfig.load(file);
        check(loaded.equals(new DoomConfig(true, "/a.jar", "/b.wad", 3, 96)), loaded.toString());

        refused(new DoomConfig(false, jar.toString(), wad.toString(), 2, 96), 403, "doom.enabled");
        refused(new DoomConfig(true, "", wad.toString(), 2, 96), 502, "doom.jar");
        refused(new DoomConfig(true, jar.toString(), dir.resolve("missing.wad").toString(), 2, 96), 502, "doom.wad");
        refused(new DoomConfig(true, jar.toString(), bad.toString(), 2, 96), 502, "Doom");

        var log = new ArrayList<String>();
        try (var doom = new Doom(new DoomConfig(true, jar.toString(), wad.toString(), 2, 96), log::add, 1500)) {
            var one = ask(doom, 1, "/doom/open");
            check(one.status() == 200 && text(one).matches("[0-9a-f]{32}"), text(one));
            var k = text(one);
            var v = new View(32, 10);
            decode(ask(doom, 1, "/doom/f?k=" + k + "&s=32x10&f=1"), v);
            check(near(v.dot(0, 0), 200, 0, 0) && near(v.dot(31, 9), 0, 0, 200), "process screen");

            // the key is valid only for the computer that opened it; no injecting a line into the pipe
            check(ask(doom, 2, "/doom/f?k=" + k + "&s=32x10").status() == 404, "another computer saw");
            check(ask(doom, 2, "/doom/k?k=" + k + "&t=13&q=1").status() == 404, "another computer controlled");
            check(ask(doom, 2, "/doom/close?k=" + k).status() == 404, "another computer closed");
            check(ask(doom, 1, "/doom/f?k=" + k + "&s=32x10\n9 /k?t=13&q=9").status() == 400, "line break");
            check(ask(doom, 1, "/doom/ok?k=" + k).status() == 404, "path that is not the computer's");

            check(ask(doom, 1, "/doom/k?k=" + k + "&t=173&q=1").status() == 200, "key");
            long t = System.nanoTime();
            do {
                decode(ask(doom, 1, "/doom/f?k=" + k + "&s=32x10"), v);
            } while (!near(v.dot(0, 0), 0, 200, 0) && System.nanoTime() - t < 2_000_000_000L);
            long ms = (System.nanoTime() - t) / 1_000_000;
            check(near(v.dot(0, 0), 0, 200, 0) && ms < 150, "key delay: " + ms + " ms");

            // cap of 2; the same computer replaces its match
            check(ask(doom, 2, "/doom/open").status() == 200, "second");
            check(ask(doom, 3, "/doom/open").status() == 429, "cap");
            var again = ask(doom, 1, "/doom/open");
            check(again.status() == 200 && ask(doom, 1, "/doom/f?k=" + k + "&s=32x10").status() == 404, "reopen");
            var k1 = text(again);

            // quitting from the game menu ends the match
            ask(doom, 1, "/doom/k?k=" + k1 + "&t=255&q=1");
            Reply r;
            for (int i = 0; i < 50 && (r = ask(doom, 1, "/doom/f?k=" + k1 + "&s=32x10&f=1")).status() == 200; i++) Thread.sleep(20);
            r = ask(doom, 1, "/doom/f?k=" + k1 + "&s=32x10");
            check(r.status() == 410 || r.status() == 404, "after quitting: " + r.status() + " " + text(r));
            check(doom.processes().size() == 1, "processos " + doom.processes().size());

            // computer powered off (mod)
            doom.closeComputer(2);
            check(doom.processes().isEmpty(), "closeComputer");

            // computer vanished: nobody asks for a frame
            check(ask(doom, 4, "/doom/open").status() == 200, "open");
            var process = doom.processes().get(0);
            for (int i = 0; i < 200 && process.running(); i++) Thread.sleep(50);
            check(!process.running() && doom.processes().isEmpty(), "abandoned match stayed");
            // the mod's global: the reply comes by event; powering off the computer ends its match
            var events = new java.util.concurrent.LinkedBlockingQueue<Object[]>();
            var api = ChannelApi.doom(() -> 5, (name, args) -> events.add(new Object[] {name, args[0], args[1]}), doom);
            check(api.getNames()[0].equals("nexus_doom"), "global name");
            long id = api.send("/doom/open", null);
            var event = events.poll(20, TimeUnit.SECONDS);
            check(event != null && event[0].equals("nexus_doom_response") && event[1].equals(id) && event[2].equals(200), "mod event");
            check(doom.processes().size() == 1, "mod match");
            api.shutdown();
            check(doom.processes().isEmpty(), "power off the computer");
            check(ask(doom, 4, "/doom/open").status() == 200, "reopen later");
            process = doom.processes().get(0);
        }
        check(log.stream().anyMatch(l -> l.contains("computer 1")), "log " + log);
    }
}
