package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

/**
 * The process of one game: it gets requests from the relay through the pipe ("id path") and answers.
 * <pre>
 * /ok                      waits for the game to open
 * /f?s=LxA[,LxA]&amp;f=1     the next frame, only what changed since the last one (f=1: all)
 * /k?t=13,173&amp;q=7       the set of keys pressed; q grows, a late request does not count
 * </pre>
 * /f also accepts t and q. A size with "t" at the end (40x18t) is a small screen: the picture comes without the score bar, and
 * the reply carries the score and the menu as text. Reply of /f: "seq sound_bytes [text_bytes]\n",
 * the sound in DFPWM, the text in Latin-1 (1st line: the score; then the menu, '*' on the chosen one) and, per size:
 * 1 byte (1: the palette comes), 48 bytes of palette, 1 byte of lines and per line: y, x, n, text, foreground, background.
 */
final class DoomHost implements DoomGame.Io {
    private static final int SW = 320, SH = 200, BAR = 32, MAX_HELD = 16, MUSIC_KEY = 'm';
    private static final Pattern SIZES = Pattern.compile("\\d{1,3}x\\d{1,3}t?(,\\d{1,3}x\\d{1,3}t?){0,2}");
    /** the menu items are graphics: each one's name in words (the original English of Doom; the relay does not know the player's language) */
    private static final Map<String, String> ITEMS = Map.ofEntries(Map.entry("M_NGAME", "New Game"), Map.entry("M_OPTION", "Options"),
            Map.entry("M_LOADG", "Load Game"), Map.entry("M_SAVEG", "Save Game"), Map.entry("M_RDTHIS", "Read This!"),
            Map.entry("M_QUITG", "Quit Game"), Map.entry("M_EPI1", "Episode 1"), Map.entry("M_EPI2", "Episode 2"),
            Map.entry("M_EPI3", "Episode 3"), Map.entry("M_EPI4", "Episode 4"), Map.entry("M_JKILL", "I'm too young to die."),
            Map.entry("M_ROUGH", "Hey, not too rough."), Map.entry("M_HURT", "Hurt Me Plenty."), Map.entry("M_ULTRA", "Ultra-Violence."),
            Map.entry("M_NMARE", "Nightmare!"), Map.entry("M_ENDGAM", "End Game"), Map.entry("M_MESSG", "Messages"),
            Map.entry("M_DETAIL", "Detail"), Map.entry("M_SCRNSZ", "Screen Size"), Map.entry("M_MSENS", "Mouse Sensitivity"),
            Map.entry("M_SVOL", "Sound Volume"), Map.entry("M_SFXVOL", "Sfx Volume (\u00ab \u00bb)"),
            Map.entry("M_MUSVOL", "Music Volume (\u00ab \u00bb)"), Map.entry("empty slot", "(empty)"));
    private static final Pattern KEYS = Pattern.compile("(\\d{1,3}(,\\d{1,3})*)?");

    // game (guarded by this)
    private final byte[] screen = new byte[SW * SH], doomPalette = new byte[1024];
    private final DoomMixer mixer = new DoomMixer();
    private long seq;
    private String ended;
    private byte[] status = {'\n'};
    private String shownMenu = "", shownText = "";
    private DoomSaves saves; // null: saved games vanish with the game

    // keys (guarded by this)
    private final ArrayDeque<int[]> events = new ArrayDeque<>();
    private final Set<Integer> held = new HashSet<>(), fresh = new HashSet<>();
    private long keyNumber;

    // what was already sent (guarded by encoder)
    private final Object encoder = new Object();
    private final Screen shown = new Screen();
    private final byte[] shownDoomPalette = new byte[1024];
    private final Dfpwm dfpwm = new Dfpwm();
    private long sentSeq, sentAt;

    // ---- game side ----

    @Override
    public synchronized void frame(byte[] pixels, byte[] colors) {
        System.arraycopy(pixels, 0, screen, 0, screen.length);
        System.arraycopy(colors, 0, doomPalette, 0, doomPalette.length);
        seq++;
        fresh.clear();
        notifyAll();
    }

    /** releasing a key pressed after the last frame waits for the next one: otherwise a short tap is lost */
    @Override
    public synchronized int key() {
        var e = events.peek();
        if (e == null || e[0] == 0 && fresh.contains(e[1])) return -1;
        events.poll();
        if (e[0] == 1) fresh.add(e[1]);
        return e[0] << 8 | e[1];
    }

    @Override
    public synchronized void soundStart(int channel, byte[] lump, int volume, int separation) {
        mixer.start(channel, lump, volume);
    }

    @Override
    public synchronized void soundStop(int channel) {
        mixer.stop(channel);
    }

    @Override
    public synchronized boolean soundPlaying(int channel) {
        return mixer.playing(channel);
    }

    @Override
    public synchronized void soundParams(int channel, int volume, int separation) {
        mixer.volume(channel, volume);
    }

    @Override
    public synchronized void status(byte[] text) {
        status = text;
    }

    /** the game's text as the computer shows it */
    private static String words(byte[] status) {
        var lines = new String(status, StandardCharsets.ISO_8859_1).split("\n", -1);
        var score = lines[0].split(" ");
        var out = new StringBuilder();
        if (score.length == 3) {
            out.append("Health ").append(score[0]).append("%  Armor ").append(score[1]).append("%  Ammo ")
                    .append(score[2].equals("-1") ? "-" : score[2]);
        }
        out.append('\n');
        for (int i = 1; i < lines.length; i++) {
            if (lines[i].isEmpty()) continue;
            var item = lines[i].substring(1);
            out.append(lines[i].charAt(0)).append(ITEMS.getOrDefault(item, item)).append('\n');
        }
        return out.toString();
    }

    @Override
    public synchronized void musicBank(byte[] lump) {
        mixer.music.bank(lump);
    }

    @Override
    public synchronized void musicSong(byte[] lump) {
        mixer.music.song(lump);
    }

    @Override
    public synchronized void musicPlay(boolean loop) {
        mixer.music.play(loop);
    }

    @Override
    public synchronized void musicStop() {
        mixer.music.stop();
    }

    @Override
    public synchronized void musicPause(boolean on) {
        mixer.music.pause(on);
    }

    @Override
    public synchronized void musicVolume(int volume) {
        mixer.music.volume(volume);
    }

    @Override
    public void saved() {
        if (saves != null) saves.sync();
    }

    synchronized void end(String why) {
        ended = why;
        notifyAll();
    }

    // ---- relay side ----

    /** serves the pipe until its input closes */
    void pipe(InputStream in, PrintStream out) throws IOException {
        var pool = Executors.newCachedThreadPool(r -> {
            var t = new Thread(r);
            t.setDaemon(true);
            return t;
        });
        var lines = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8));
        for (String line; (line = lines.readLine()) != null; ) {
            var part = line.split(" ", 2);
            pool.execute(() -> {
                Reply r;
                try {
                    r = handle(part[1]);
                } catch (InterruptedException e) {
                    return;
                }
                synchronized (out) {
                    var head = (part[0] + " " + r.status() + " " + r.body().length + "\n").getBytes(StandardCharsets.UTF_8);
                    out.write(head, 0, head.length);
                    out.write(r.body(), 0, r.body().length);
                    out.flush();
                }
            });
        }
        pool.shutdown();
    }

    Reply handle(String target) throws InterruptedException {
        int mark = target.indexOf('?');
        var path = mark < 0 ? target : target.substring(0, mark);
        var q = new HashMap<String, String>();
        for (var pair : (mark < 0 ? "" : target.substring(mark + 1)).split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0) q.putIfAbsent(pair.substring(0, eq), pair.substring(eq + 1));
        }
        switch (path) {
            case "/ok":
                synchronized (this) {
                    long limit = System.currentTimeMillis() + 30_000;
                    while (seq == 0 && ended == null && System.currentTimeMillis() < limit) wait(100);
                    return seq > 0 ? Reply.text(200, "ok") : Reply.text(502, ended != null ? ended : Msg.of("doom_game_did_not_open", "the game did not open"));
                }
            case "/k":
                return keys(q) ? Reply.text(200, "ok") : Reply.text(400, Msg.of("invalid_request", "invalid request"));
            case "/f": {
                var sizes = sizes(q.getOrDefault("s", ""));
                if (sizes == null || q.containsKey("t") && !keys(q)) return Reply.text(400, Msg.of("invalid_request", "invalid request"));
                return next(sizes, "1".equals(q.get("f")));
            }
            default:
                return Reply.text(404, Msg.of("nothing_here", "nothing here"));
        }
    }

    private static int[][] sizes(String s) {
        if (!SIZES.matcher(s).matches()) return null;
        var out = new ArrayList<int[]>();
        for (var one : s.split(",")) {
            boolean small = one.endsWith("t");
            var p = one.substring(0, one.length() - (small ? 1 : 0)).split("x");
            int w = Integer.parseInt(p[0]), h = Integer.parseInt(p[1]);
            if (w < 8 || w > 164 || h < 3 || h > 81) return null;
            out.add(new int[] {w, h, small ? 1 : 0});
        }
        return out.toArray(int[][]::new);
    }

    private synchronized boolean keys(Map<String, String> q) {
        String list = q.getOrDefault("t", ""), number = q.getOrDefault("q", "");
        if (!KEYS.matcher(list).matches() || !number.matches("\\d{1,15}")) return false;
        var now = new LinkedHashSet<Integer>();
        for (var k : list.split(",")) {
            if (k.isEmpty()) continue;
            int code = Integer.parseInt(k);
            if (code < 1 || code > 255) return false;
            now.add(code);
        }
        if (now.size() > MAX_HELD) return false;
        long n = Long.parseLong(number);
        if (n <= keyNumber) return true;
        keyNumber = n;
        for (var code : held) if (!now.contains(code) && events.size() < 256) events.add(new int[] {0, code});
        for (var code : now) if (!held.contains(code) && events.size() < 256) events.add(new int[] {1, code});
        // M turns the music on and off here: the game does not see the key
        if (now.contains(MUSIC_KEY) && !held.contains(MUSIC_KEY)) mixer.muted = !mixer.muted;
        events.removeIf(e -> e[1] == MUSIC_KEY);
        held.clear();
        held.addAll(now);
        return true;
    }

    /** waits for something new (up to 1 s), at most 20 replies per second */
    private Reply next(int[][] sizes, boolean full) throws InterruptedException {
        synchronized (encoder) {
            long limit = System.currentTimeMillis() + 1000;
            full |= shown.resize(sizes);
            while (true) {
                long wait = sentAt + 45 - System.currentTimeMillis();
                if (wait > 0) Thread.sleep(wait);
                byte[] pixels = new byte[SW * SH], colors = new byte[1024];
                byte[] sound;
                String text;
                long now;
                synchronized (this) {
                    while (!full && seq == sentSeq && ended == null && System.currentTimeMillis() < limit) wait(20);
                    if (ended != null) return Reply.text(410, ended);
                    if (seq == 0) {
                        if (System.currentTimeMillis() >= limit) return Reply.text(502, Msg.of("doom_game_did_not_open", "the game did not open"));
                        wait(20);
                        continue;
                    }
                    System.arraycopy(screen, 0, pixels, 0, pixels.length);
                    System.arraycopy(doomPalette, 0, colors, 0, colors.length);
                    now = seq;
                    text = Arrays.stream(sizes).anyMatch(s -> s[2] == 1) ? words(status) : null;
                    var pcm = mixer.take();
                    sound = dfpwm.encode(pcm, pcm.length);
                }
                sentSeq = now;
                var body = new ByteArrayOutputStream();
                var written = text == null ? null : text.getBytes(StandardCharsets.ISO_8859_1);
                body.writeBytes((now + " " + sound.length + (text == null ? "" : " " + written.length) + "\n").getBytes(StandardCharsets.UTF_8));
                body.writeBytes(sound);
                boolean news = false;
                if (text != null) {
                    body.writeBytes(written);
                    // the menu changed: what was under the old text is drawn again
                    var menu = text.substring(text.indexOf('\n'));
                    if (!menu.equals(shownMenu)) {
                        shownMenu = menu;
                        shown.redrawSmall();
                        news = true;
                    }
                    news |= !text.equals(shownText);
                    shownText = text;
                }
                news |= encode(pixels, colors, sizes, full, body);
                if (news || sound.length > 0 || full || System.currentTimeMillis() >= limit) {
                    sentAt = System.currentTimeMillis();
                    return new Reply(200, body.toByteArray(), "application/octet-stream");
                }
                Thread.sleep(20);
            }
        }
    }

    private boolean encode(byte[] pixels, byte[] colors, int[][] sizes, boolean full, ByteArrayOutputStream body) {
        var rgb = rgb(pixels, colors);
        var dots = new byte[sizes.length][];
        // a small screen reads the score bar as text: its picture leaves the bar out
        boolean level = status[0] != '\n', text = false;
        for (int i = 0; i < sizes.length; i++) {
            boolean small = sizes[i][2] == 1;
            text |= small;
            dots[i] = Screen.dots(rgb, SW, small && level ? SH - BAR : SH, sizes[i][0] * 2, sizes[i][1] * 3);
        }
        boolean flash = !Arrays.equals(colors, shownDoomPalette);
        System.arraycopy(colors, 0, shownDoomPalette, 0, colors.length);
        return shown.encode(dots, full, flash, text, body);
    }

    /** the Doom screen (indices in a BGRA palette) as RGB */
    private static byte[] rgb(byte[] pixels, byte[] colors) {
        var out = new byte[SW * SH * 3];
        for (int i = 0, at = 0; i < SW * SH; i++, at += 3) {
            int c = (pixels[i] & 255) * 4;
            out[at] = colors[c + 2];
            out[at + 1] = colors[c + 1];
            out[at + 2] = colors[c];
        }
        return out;
    }

    /**
     * Runs the game on a thread and serves the standard input. The game writes to a folder that vanishes with the game;
     * with -Dnexusdoom.saves=FOLDER the saved games come from there and go back there.
     */
    static void serve(DoomGame game) throws IOException {
        var host = new DoomHost();
        var out = System.out;
        System.setOut(System.err); // nothing but the replies goes out on the pipe
        var home = Files.createTempDirectory("nexus-doom");
        var store = System.getProperty("nexusdoom.saves");
        if (store != null) {
            host.saves = new DoomSaves(Path.of(store), home);
            host.saves.restore();
        }
        Runtime.getRuntime().addShutdownHook(new Thread(() -> delete(home)));
        var thread = new Thread(null, () -> {
            try {
                game.run(host, home);
                host.end(Msg.of("doom_game_closed", "the game closed"));
            } catch (Throwable e) {
                System.err.println("[nexus-doom] " + e);
                host.end(Msg.of("doom_game_stopped", "the game stopped; see the server log"));
            }
        }, "doom", 4 << 20);
        thread.setDaemon(true);
        thread.start();
        host.pipe(System.in, out);
    }

    private static void delete(Path dir) {
        try (var files = Files.walk(dir)) {
            files.sorted(Comparator.reverseOrder()).forEach(p -> p.toFile().delete());
        } catch (IOException ignored) {
            // only a temporary folder is left over
        }
    }
}
