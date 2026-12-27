package dev.mapree.nexusrelay;

import java.io.*;
import java.nio.charset.StandardCharsets;
import java.nio.file.*;
import java.util.*;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;

/**
 * O processo de um jogo: recebe do relay pelo cano ("id caminho") e responde.
 * <pre>
 * /ok                      espera o jogo abrir
 * /f?s=LxA[,LxA]&amp;f=1     o proximo quadro, so o que mudou desde o ultimo (f=1: tudo)
 * /k?t=13,173&amp;q=7       o conjunto de teclas apertadas; q cresce, pedido atrasado nao vale
 * </pre>
 * /f aceita tambem t e q. Um tamanho com "t" no fim (40x18t) e de tela pequena: a imagem sai sem a barra do
 * placar e a resposta leva placar e menu em texto. Resposta do /f: "seq bytes_de_som [bytes_de_texto]\n",
 * o som em DFPWM, o texto em Latin-1 (1a linha: o placar; depois o menu, '*' no escolhido) e, por tamanho:
 * 1 byte (1: vem a paleta), 48 bytes de paleta, 1 byte de linhas e por linha: y, x, n, texto, frente, fundo.
 */
final class DoomHost implements DoomGame.Io {
    private static final int SW = 320, SH = 200, BAR = 32, MAX_HELD = 16, MUSIC_KEY = 'm';
    private static final Pattern SIZES = Pattern.compile("\\d{1,3}x\\d{1,3}t?(,\\d{1,3}x\\d{1,3}t?){0,2}");
    /** os itens dos menus sao graficos: o nome de cada um em palavras */
    private static final Map<String, String> ITEMS = Map.ofEntries(Map.entry("M_NGAME", "Novo jogo"), Map.entry("M_OPTION", "Op\u00e7\u00f5es"),
            Map.entry("M_LOADG", "Carregar jogo"), Map.entry("M_SAVEG", "Salvar jogo"), Map.entry("M_RDTHIS", "Leia isto"),
            Map.entry("M_QUITG", "Sair"), Map.entry("M_EPI1", "Epis\u00f3dio 1"), Map.entry("M_EPI2", "Epis\u00f3dio 2"),
            Map.entry("M_EPI3", "Epis\u00f3dio 3"), Map.entry("M_EPI4", "Epis\u00f3dio 4"), Map.entry("M_JKILL", "Muito f\u00e1cil"),
            Map.entry("M_ROUGH", "F\u00e1cil"), Map.entry("M_HURT", "Normal"), Map.entry("M_ULTRA", "Dif\u00edcil"),
            Map.entry("M_NMARE", "Pesadelo"), Map.entry("M_ENDGAM", "Encerrar a partida"), Map.entry("M_MESSG", "Mensagens"),
            Map.entry("M_DETAIL", "Detalhe"), Map.entry("M_SCRNSZ", "Tamanho da tela"), Map.entry("M_MSENS", "Sensibilidade"),
            Map.entry("M_SVOL", "Volume do som"), Map.entry("M_SFXVOL", "Efeitos (\u00ab \u00bb)"),
            Map.entry("M_MUSVOL", "M\u00fasica (\u00ab \u00bb)"), Map.entry("empty slot", "(vazio)"));
    private static final Pattern KEYS = Pattern.compile("(\\d{1,3}(,\\d{1,3})*)?");

    // jogo (protegido por this)
    private final byte[] screen = new byte[SW * SH], doomPalette = new byte[1024];
    private final DoomMixer mixer = new DoomMixer();
    private long seq;
    private String ended;
    private byte[] status = {'\n'};
    private String shownMenu = "", shownText = "";
    private DoomSaves saves; // null: os jogos salvos somem com a partida

    // teclas (protegidas por this)
    private final ArrayDeque<int[]> events = new ArrayDeque<>();
    private final Set<Integer> held = new HashSet<>(), fresh = new HashSet<>();
    private long keyNumber;

    // o que ja foi mandado (protegido por encoder)
    private final Object encoder = new Object();
    private final Screen shown = new Screen();
    private final byte[] shownDoomPalette = new byte[1024];
    private final Dfpwm dfpwm = new Dfpwm();
    private long sentSeq, sentAt;

    // ---- lado do jogo ----

    @Override
    public synchronized void frame(byte[] pixels, byte[] colors) {
        System.arraycopy(pixels, 0, screen, 0, screen.length);
        System.arraycopy(colors, 0, doomPalette, 0, doomPalette.length);
        seq++;
        fresh.clear();
        notifyAll();
    }

    /** soltar uma tecla apertada depois do ultimo quadro espera o proximo: senao o toque curto some */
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

    /** o texto do jogo como o computador mostra */
    private static String words(byte[] status) {
        var lines = new String(status, StandardCharsets.ISO_8859_1).split("\n", -1);
        var score = lines[0].split(" ");
        var out = new StringBuilder();
        if (score.length == 3) {
            out.append("Vida ").append(score[0]).append("%  Armadura ").append(score[1]).append("%  Muni\u00e7\u00e3o ")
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

    // ---- lado do relay ----

    /** atende o cano ate a entrada fechar */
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
                    return seq > 0 ? Reply.text(200, "ok") : Reply.text(502, ended != null ? ended : "o jogo n\u00e3o abriu");
                }
            case "/k":
                return keys(q) ? Reply.text(200, "ok") : Reply.text(400, "pedido inv\u00e1lido");
            case "/f": {
                var sizes = sizes(q.getOrDefault("s", ""));
                if (sizes == null || q.containsKey("t") && !keys(q)) return Reply.text(400, "pedido inv\u00e1lido");
                return next(sizes, "1".equals(q.get("f")));
            }
            default:
                return Reply.text(404, "nada aqui");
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
        // M liga e desliga a musica aqui mesmo: o jogo nao ve a tecla
        if (now.contains(MUSIC_KEY) && !held.contains(MUSIC_KEY)) mixer.muted = !mixer.muted;
        events.removeIf(e -> e[1] == MUSIC_KEY);
        held.clear();
        held.addAll(now);
        return true;
    }

    /** espera algo novo (ate 1 s), no maximo 20 respostas por segundo */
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
                        if (System.currentTimeMillis() >= limit) return Reply.text(502, "o jogo n\u00e3o abriu");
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
                    // o menu mudou: o que estava por baixo do texto antigo vai de novo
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

    /** a tela do Doom (indices numa paleta BGRA) em RGB */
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
     * Roda o jogo numa thread e atende a entrada padrao. O jogo grava numa pasta que some com a partida;
     * com -Dnexusdoom.saves=PASTA os jogos salvos vem de la e voltam para la.
     */
    static void serve(DoomGame game) throws IOException {
        var host = new DoomHost();
        var out = System.out;
        System.setOut(System.err); // nada alem das respostas sai no cano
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
                host.end("o jogo fechou");
            } catch (Throwable e) {
                System.err.println("[nexus-doom] " + e);
                host.end("o jogo parou; veja o log do servidor");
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
            // sobra so uma pasta temporaria
        }
    }
}
