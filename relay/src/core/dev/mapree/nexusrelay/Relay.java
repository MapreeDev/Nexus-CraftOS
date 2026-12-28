package dev.mapree.nexusrelay;

import com.sun.net.httpserver.HttpServer;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.security.SecureRandom;
import java.util.*;
import java.util.concurrent.*;
import java.util.regex.Pattern;

/** The requests of the relay, over HTTP or the mod pipe. */
public final class Relay {
    private static final int MAX_SESSIONS = 4, IDLE_SECONDS = 60;
    private static final Pattern CHUNK = Pattern.compile("/(c|close)/([0-9a-f]{12})(?:/(\\d{1,6}))?");
    private static final Pattern SIZE = Pattern.compile("(\\d{1,3})x(\\d{1,3})");
    private static final Pattern PIECE = Pattern.compile("/up/([0-9a-f]{12})"), ID = Pattern.compile("[0-9a-f]{12}");
    private static final String CSS = """
            body{margin:0;background:#0f0f0f;color:#f1f1f1}a{color:#f1f1f1;display:block}.t{background:#212121;padding:8px 16px;display:flex;gap:16px;align-items:center}
            .t b{color:#ff0033}.t .s{background:#3d3d3d;padding:0 16px;flex:1}.g{display:grid;grid-template-columns:repeat(auto-fill,minmax(200px,1fr));gap:16px;padding:16px}
            img{width:100%;aspect-ratio:4/3;object-fit:cover}.c{color:#aaaaaa}h3{margin:16px 16px 0;color:#ff0033}""";

    /** something to play, on a page of the relay */
    interface Card {
        String link();

        /** null: no picture */
        String image();

        String title();

        String channel();

        long seconds();
    }

    private enum Site {
        YOUTUBE("YouTube", "https://www.youtube.com/", "yt", "#ff0033"), SOUNDCLOUD("SoundCloud", "https://soundcloud.com/", "sc", "#ff7733");

        final String name, home, word, color;

        Site(String name, String home, String word, String color) {
            this.name = name;
            this.home = home;
            this.word = word;
            this.color = color;
        }
    }

    private final Map<String, Session> sessions = new LinkedHashMap<>();
    private final SecureRandom random = new SecureRandom();
    private final Uploads uploads = new Uploads();

    private final Net net;

    Relay() {
        this(new Net());
    }

    Relay(Net net) {
        this.net = net;
        var timer = Executors.newSingleThreadScheduledExecutor(r -> {
            var t = new Thread(r);
            t.setDaemon(true);
            return t;
        });
        timer.scheduleWithFixedDelay(this::reap, 10, 10, TimeUnit.SECONDS);
    }

    /** java -jar nexus-relay.jar [port] [address]  |  --pipe (used by the mod) */
    public static void main(String[] args) throws Exception {
        var relay = new Relay();
        if (args.length > 0 && args[0].equals("--pipe")) {
            relay.pipe(System.in, System.out);
            System.exit(0);
        }
        var address = new InetSocketAddress(args.length > 1 ? args[1] : "127.0.0.1", args.length > 0 ? Integer.parseInt(args[0]) : 8791);
        var tunnels = new Tunnels(TunnelConfig.load(TunnelConfig.FILE), System.out::println);
        var doom = new Doom(DoomConfig.load(TunnelConfig.FILE), System.out::println);
        var server = relay.serve(address);
        server.createContext("/tunnel/", tunnels::control);
        server.createContext("/doom/", doom::control);
        var gpu = new Gpu(GpuConfig.load(TunnelConfig.FILE), System.out::println);
        server.createContext("/gpu/", gpu::control);
        Runtime.getRuntime().addShutdownHook(new Thread(gpu::close));
        Runtime.getRuntime().addShutdownHook(new Thread(doom::close));
        Runtime.getRuntime().addShutdownHook(new Thread(tunnels::close));
        System.out.println("nexus-relay at http://" + address.getHostString() + ":" + address.getPort());
    }

    HttpServer serve(InetSocketAddress address) throws IOException {
        var server = HttpServer.create(address, 0);
        server.createContext("/", x -> {
            try (x) {
                var u = x.getRequestURI();
                var body = x.getRequestMethod().equals("POST") ? x.getRequestBody().readNBytes(Uploads.PIECE + 1) : null;
                var r = handle(u.getRawPath() + (u.getRawQuery() == null ? "" : "?" + u.getRawQuery()), body);
                x.getResponseHeaders().set("Content-Type", r.type());
                x.sendResponseHeaders(r.status(), r.body().length == 0 ? -1 : r.body().length);
                x.getResponseBody().write(r.body());
            }
        });
        server.setExecutor(Executors.newFixedThreadPool(16));
        server.start();
        return server;
    }

    void pipe(InputStream in, PrintStream out) throws IOException {
        System.setOut(System.err); // only responses go out on the pipe
        var pool = Executors.newFixedThreadPool(16);
        var from = new DataInputStream(new BufferedInputStream(in));
        for (String line; (line = line(from)) != null; ) {
            var part = line.split(" ");
            // "id path" or "id path size", then the body bytes
            var body = part.length > 2 ? from.readNBytes(Integer.parseInt(part[2])) : null;
            pool.execute(() -> {
                var r = handle(part[1], body);
                synchronized (out) {
                    var head = (part[0] + " " + r.status() + " " + r.body().length + "\n").getBytes(StandardCharsets.UTF_8);
                    out.write(head, 0, head.length);
                    out.write(r.body(), 0, r.body().length);
                    out.flush();
                }
            });
        }
    }

    private static String line(InputStream in) throws IOException {
        var out = new ByteArrayOutputStream();
        for (int c = in.read(); c != '\n'; c = in.read()) {
            if (c < 0) return null;
            out.write(c);
        }
        return out.toString(StandardCharsets.UTF_8);
    }

    Reply handle(String target) {
        return handle(target, null);
    }

    /** body: a piece of an uploaded video, or null */
    Reply handle(String target, byte[] body) {
        try {
            int mark = target.indexOf('?');
            var path = mark < 0 ? target : target.substring(0, mark);
            var q = query(mark < 0 ? "" : target.substring(mark + 1));
            switch (path) {
                case "/ok": return Reply.text(200, "ok");
                case "/home": return home();
                case "/search": {
                    var s = words(q);
                    var items = s.isEmpty() ? List.<YouTube.Item>of() : YouTube.search(s, 12);
                    return page(s + " - YouTube", Collections.singletonMap(null, items));
                }
                case "/list": {
                    var url = YouTube.listUrl(q);
                    if (url == null) return Reply.text(400, Msg.of("invalid_request", "invalid request"));
                    var list = YouTube.list(url);
                    return page(list.title() + " - YouTube", Map.of(list.title(), list.items()));
                }
                case "/sc/home": return musicHome();
                case "/sc/search": {
                    var s = words(q);
                    var items = s.isEmpty() ? List.<SoundCloud.Item>of() : SoundCloud.search(s);
                    return page(Site.SOUNDCLOUD, s + " - SoundCloud", Collections.singletonMap(null, items));
                }
                case "/sc/list": {
                    var p = q.getOrDefault("p", "");
                    if (!SoundCloud.LIST.matcher(p).matches()) return Reply.text(400, Msg.of("invalid_request", "invalid request"));
                    var list = SoundCloud.list(p);
                    return page(Site.SOUNDCLOUD, list.title() + " - SoundCloud", Map.of(list.title(), list.items()));
                }
                case "/open": return open(q);
                case "/up": {
                    var size = q.getOrDefault("size", "");
                    if (!size.matches("[1-9]\\d{0,7}") || Integer.parseInt(size) > Uploads.LARGEST) return Reply.text(400, Msg.of("invalid_request", "invalid request"));
                    var id = id();
                    uploads.add(id, Integer.parseInt(size));
                    return Reply.text(200, id);
                }
                default:
            }
            var piece = PIECE.matcher(path);
            if (piece.matches()) {
                var at = q.getOrDefault("at", "");
                return at.matches("\\d{1,8}") ? uploads.put(piece.group(1), Integer.parseInt(at), body) : Reply.text(400, Msg.of("invalid_request", "invalid request"));
            }
            var m = CHUNK.matcher(path);
            if (m.matches()) {
                Session s;
                synchronized (sessions) {
                    s = m.group(1).equals("close") ? sessions.remove(m.group(2)) : sessions.get(m.group(2));
                }
                if (s != null) {
                    if (m.group(1).equals("close")) {
                        s.close();
                        return Reply.text(200, "ok");
                    }
                    var r = s.get(m.group(3) == null ? 0 : Integer.parseInt(m.group(3)));
                    if (r.status() == 502 && s.clip instanceof YouTube.Info i) YouTube.forget(i); // the address may have expired
                    if (r.status() == 502 && s.clip instanceof SoundCloud.Track i) SoundCloud.forget(i);
                    return r;
                }
            }
            return Reply.text(404, Msg.of("nothing_here", "nothing here"));
        } catch (Exception | LinkageError e) {
            var msg = String.valueOf(e.getMessage());
            // a cut would break the head of a message
            return Reply.text(502, msg.startsWith("[") ? msg : msg.substring(0, Math.min(200, msg.length())));
        }
    }

    private static String words(Map<String, String> q) {
        var s = q.getOrDefault("q", "").strip();
        return s.substring(0, Math.min(100, s.length()));
    }

    private Reply open(Map<String, String> q) throws IOException {
        var id = q.getOrDefault("v", "");
        var url = q.get("u");
        var file = q.get("f");
        var music = q.get("sc");
        List<int[]> sizes = new ArrayList<>();
        boolean bad = false;
        for (var s : q.getOrDefault("s", "").split(",")) {
            var m = SIZE.matcher(s);
            if (!m.matches() || sizes.size() == 3) continue;
            int w = Integer.parseInt(m.group(1)), h = Integer.parseInt(m.group(2));
            bad |= w < 8 || w > 164 || h < 3 || h > 81;
            sizes.add(new int[] {w, h});
        }
        boolean what = file != null ? ID.matcher(file).matches() : music != null ? SoundCloud.TRACK.matcher(music).matches() : url != null || YouTube.ID.matcher(id).matches();
        if (!what || sizes.isEmpty() || bad) return Reply.text(400, Msg.of("invalid_request", "invalid request"));
        int start = (int) Math.max(0, Math.min(86400, Double.parseDouble(q.getOrDefault("t", "0"))));
        Clip clip;
        if (file == null) {
            clip = music != null ? SoundCloud.track(net, music) : url == null ? YouTube.info(id) : Web.open(net, url, q.get("r"));
        } else {
            var data = uploads.get(file);
            if (data == null) return uploads.has(file) ? Reply.text(409, Msg.of("upload_incomplete", "The video did not arrive whole")) : Uploads.gone();
            clip = Web.file(data);
        }
        var session = new Session(clip, sizes.toArray(int[][]::new), start, new Tone(q.getOrDefault("e", "normal")));
        var sid = id();
        synchronized (sessions) {
            sessions.put(sid, session);
            while (sessions.size() > MAX_SESSIONS) {
                var oldest = Collections.min(sessions.entrySet(), Comparator.comparingLong(e -> e.getValue().used)).getKey();
                sessions.remove(oldest).close();
            }
        }
        return Reply.text(200, sid + " " + clip.duration() + " " + Session.SECS + (clip.live() ? " vivo" : "") + "\n" + clip.title());
    }

    private String id() {
        return String.format("%012x", random.nextLong() >>> 16);
    }

    private void reap() {
        uploads.reap();
        synchronized (sessions) {
            sessions.values().removeIf(s -> {
                boolean old = System.currentTimeMillis() - s.used > IDLE_SECONDS * 1000;
                if (old) s.close();
                return old;
            });
        }
    }

    private Reply home() throws Exception {
        Map<String, List<YouTube.Item>> sections = new LinkedHashMap<>();
        sections.put(Msg.of("yt_free", "Free movies"), YouTube.LIVRES.entrySet().stream()
                .map(e -> new YouTube.Item(e.getKey(), e.getValue().title(), "Blender", e.getValue().duration())).toList());
        String[][] names = {{"Minecraft", "minecraft brasil"}, {Msg.of("yt_music", "Music"), "musicas mais tocadas clipe oficial"}, {"Games", "gameplay brasil"}};
        var found = Arrays.stream(names).map(n -> CompletableFuture.supplyAsync(() -> {
            try {
                return YouTube.search(n[1], 6);
            } catch (IOException e) {
                throw new CompletionException(e);
            }
        })).toList();
        String problem = null;
        for (int i = 0; i < names.length; i++) {
            try {
                sections.put(names[i][0], found.get(i).join());
            } catch (CompletionException e) {
                problem = e.getCause().getMessage(); // the free movies stay on the page
            }
        }
        var r = page("YouTube", sections);
        if (problem == null) return r;
        var body = new String(r.body(), StandardCharsets.UTF_8) + "<p>" + escape(problem);
        return new Reply(200, body.getBytes(StandardCharsets.UTF_8), r.type());
    }

    private static Reply musicHome() throws IOException {
        Map<String, List<SoundCloud.Item>> sections = new LinkedHashMap<>();
        sections.put(Msg.of("sc_trending", "Trending"), SoundCloud.trending());
        return page(Site.SOUNDCLOUD, "SoundCloud", sections);
    }

    static Reply page(String title, Map<String, List<YouTube.Item>> sections) {
        return page(Site.YOUTUBE, title, sections);
    }

    static Reply music(String title, Map<String, List<SoundCloud.Item>> sections) {
        return page(Site.SOUNDCLOUD, title, sections);
    }

    private static Reply page(Site site, String title, Map<String, ? extends List<? extends Card>> sections) {
        var search = site == Site.YOUTUBE ? Msg.of("yt_search", "Search video...") : Msg.of("sc_search", "Search music...");
        var b = new StringBuilder("<!doctype html><title>").append(escape(title)).append("</title><style>").append(CSS.replace("#ff0033", site.color))
                .append("</style><div class=t><a href=\"").append(site.home).append("\"><b>").append(site.name)
                .append("</b></a><a class=s href=\"browser:edit:").append(site.word).append(" \">").append(search).append("</a></div>");
        sections.forEach((name, items) -> {
            if (name != null) b.append("<h3>").append(escape(name)).append("</h3>");
            b.append("<div class=g>");
            for (Card x : items) {
                b.append("<a href=\"").append(escape(x.link())).append("\">");
                if (x.image() != null) b.append("<img src=\"").append(escape(x.image())).append("\" alt=\"\">");
                b.append("<div>").append(escape(x.title())).append("</div><div class=c>")
                        .append(escape(x.channel())).append(' ').append(clock(x.seconds())).append("</div></a>");
            }
            b.append("</div>");
            if (items.isEmpty()) b.append("<p>").append(Msg.of("yt_nothing", "Nothing found")).append("</p>");
        });
        return new Reply(200, b.toString().getBytes(StandardCharsets.UTF_8), "text/html; charset=utf-8");
    }

    private static String clock(long s) {
        if (s <= 0) return "";
        return s >= 3600 ? String.format("%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String.format("%d:%02d", s / 60, s % 60);
    }

    private static String escape(String s) {
        return s == null ? "" : s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;").replace("'", "&#x27;");
    }

    private static Map<String, String> query(String q) {
        Map<String, String> out = new HashMap<>();
        for (var pair : q.split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0) out.putIfAbsent(pair.substring(0, eq), URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8));
        }
        return out;
    }
}
