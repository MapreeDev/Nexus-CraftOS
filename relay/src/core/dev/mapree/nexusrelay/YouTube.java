package dev.mapree.nexusrelay;

import org.schabi.newpipe.extractor.InfoItem;
import org.schabi.newpipe.extractor.NewPipe;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.channel.ChannelInfo;
import org.schabi.newpipe.extractor.channel.tabs.*;
import org.schabi.newpipe.extractor.downloader.*;
import org.schabi.newpipe.extractor.exceptions.*;
import org.schabi.newpipe.extractor.localization.*;
import org.schabi.newpipe.extractor.playlist.PlaylistInfo;
import org.schabi.newpipe.extractor.stream.*;

import java.io.IOException;
import java.net.URI;
import java.net.URLEncoder;
import java.net.http.*;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

/** YouTube through NewPipeExtractor. Only accepts IDs: never an address chosen by the player. */
final class YouTube {
    static final String BLOQUEIO = Msg.of("youtube_bot_check", "YouTube asked for confirmation that this is not a robot. Try again later.");
    static final Pattern ID = Pattern.compile("[\\w-]{11}");

    record Info(String title, int duration, String videoUrl, String audioUrl, String userAgent) implements Clip {
        private boolean muxed() {
            return audioUrl == null || audioUrl.equals(videoUrl);
        }

        @Override
        public Media video(int[][] sizes, double start) throws IOException {
            return new Media(videoUrl, sizes, muxed(), start, userAgent);
        }

        @Override
        public Media audio(double start) throws IOException {
            return muxed() ? null : new Media(audioUrl, new int[0][], true, start, userAgent);
        }
    }

    record Item(String id, String title, String channel, long seconds) implements Relay.Card {
        @Override
        public String link() {
            return "https://www.youtube.com/watch?v=" + id;
        }

        @Override
        public String image() {
            return "https://i.ytimg.com/vi/" + id + "/mqdefault.jpg";
        }
    }

    record Listing(String title, List<Item> items) {}

    private static final Pattern CHANNEL = Pattern.compile("(channel/|c/|user/|@)([\\p{L}\\p{N}._-]{1,64})");
    private static final Pattern PLAYLIST = Pattern.compile("[\\w-]{10,64}");

    record Cached<T>(long until, T value) {}

    // open movies from Blender (CC BY), straight from the official site: they play even when YouTube refuses
    private static final String B = "https://download.blender.org/";
    static final Map<String, Info> LIVRES = new LinkedHashMap<>();

    static {
        livre("R6MlUcmOul8", "Tears of Steel", 734, B + "demo/movies/ToS/tears_of_steel_720p.mov");
        livre("TLkA0RELQ1g", "Elephants Dream", 654, B + "ED/ED_1024.avi");
        livre("eRsGyueVLvQ", "Sintel (trailer)", 52, B + "durian/trailer/sintel_trailer-480p.mp4");
    }

    private static void livre(String id, String title, int secs, String url) {
        LIVRES.put(id, new Info(title, secs, url, null, null));
    }

    private static final Map<String, Cached<Info>> VIDEOS = new ConcurrentHashMap<>();
    private static final Map<String, Cached<List<Item>>> SEARCHES = new ConcurrentHashMap<>();
    private static final Map<String, Cached<Listing>> LISTS = new ConcurrentHashMap<>();
    private static boolean ready;

    /** the extractor, shared with SoundCloud */
    static synchronized void init() {
        if (!ready) NewPipe.init(new Http(), new Localization("pt", "BR"), new ContentCountry("BR"));
        ready = true;
    }

    static Info info(String id) throws IOException {
        if (LIVRES.containsKey(id)) return LIVRES.get(id);
        var c = VIDEOS.get(id);
        if (c != null && System.currentTimeMillis() < c.until) return c.value;
        init();
        try {
            var s = StreamInfo.getInfo(ServiceList.YouTube, "https://www.youtube.com/watch?v=" + id);
            var muxed = pick(s.getVideoStreams());
            var only = pick(s.getVideoOnlyStreams());
            var sound = s.getAudioStreams().stream().filter(YouTube::direct)
                    .min(Comparator.comparingInt(a -> Math.abs(a.getAverageBitrate() - 128))).orElse(null);
            String video, audio;
            if (muxed != null) {
                video = audio = muxed.getContent();
            } else if (only != null) {
                video = only.getContent();
                audio = sound == null ? null : sound.getContent();
            } else {
                throw new IOException(Msg.of("youtube_no_format", "YouTube did not offer a format I know how to play"));
            }
            var info = new Info(s.getName(), (int) s.getDuration(), video, audio, null);
            if (VIDEOS.size() > 50) VIDEOS.clear();
            VIDEOS.put(id, new Cached<>(expires(video), info));
            return info;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    // the largest up to 360p, preferring H.264 (the natives have no AV1 decoder)
    private static VideoStream pick(List<VideoStream> all) {
        Comparator<VideoStream> h264 = Comparator.comparing(v -> String.valueOf(v.getCodec()).startsWith("avc"));
        return all.stream().filter(v -> direct(v) && height(v) <= 360 && !String.valueOf(v.getCodec()).startsWith("av01"))
                .max(h264.thenComparingInt(YouTube::height)).orElse(null);
    }

    private static boolean direct(org.schabi.newpipe.extractor.stream.Stream s) {
        return s.isUrl() && s.getDeliveryMethod() == DeliveryMethod.PROGRESSIVE_HTTP;
    }

    private static int height(VideoStream v) {
        var m = Pattern.compile("^(\\d+)p").matcher(v.getResolution());
        return m.find() ? Integer.parseInt(m.group(1)) : 0;
    }

    private static long expires(String url) {
        var m = Pattern.compile("[?&/]expire[=/](\\d+)").matcher(url);
        return (m.find() ? Long.parseLong(m.group(1)) * 1000 : System.currentTimeMillis() + 600_000) - 300_000;
    }

    static void forget(Info info) {
        VIDEOS.values().removeIf(c -> c.value == info);
    }

    static List<Item> search(String q, int n) throws IOException {
        var key = n + " " + q;
        var c = SEARCHES.get(key);
        if (c != null && System.currentTimeMillis() < c.until) return c.value;
        init();
        try {
            var search = ServiceList.YouTube.getSearchExtractor(q, List.of("videos"), "");
            search.fetchPage();
            var out = items(search.getInitialPage().getItems(), n);
            if (SEARCHES.size() > 100) SEARCHES.clear();
            SEARCHES.put(key, new Cached<>(System.currentTimeMillis() + 900_000, out));
            return out;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    private static List<Item> items(List<? extends InfoItem> found, int n) {
        List<Item> out = new ArrayList<>();
        for (var x : found) {
            if (out.size() == n || !(x instanceof StreamInfoItem v)) continue;
            var m = Pattern.compile("[?&]v=([\\w-]{11})").matcher(v.getUrl());
            if (m.find()) out.add(new Item(m.group(1), v.getName(), v.getUploaderName(), v.getDuration()));
        }
        return out;
    }

    /** c=channel or p=playlist become a youtube.com address; null if it is not a known form */
    static String listUrl(Map<String, String> q) {
        var channel = CHANNEL.matcher(q.getOrDefault("c", ""));
        if (channel.matches()) return "https://www.youtube.com/" + channel.group(1) + URLEncoder.encode(channel.group(2), StandardCharsets.UTF_8);
        var id = q.getOrDefault("p", "");
        return PLAYLIST.matcher(id).matches() ? "https://www.youtube.com/playlist?list=" + id : null;
    }

    static Listing list(String url) throws IOException {
        var c = LISTS.get(url);
        if (c != null && System.currentTimeMillis() < c.until) return c.value;
        init();
        try {
            Listing out;
            if (url.contains("/playlist?")) {
                var info = PlaylistInfo.getInfo(ServiceList.YouTube, url);
                out = new Listing(info.getName(), items(info.getRelatedItems(), 30));
            } else {
                var info = ChannelInfo.getInfo(ServiceList.YouTube, url);
                var tab = info.getTabs().stream().filter(t -> t.getContentFilters().contains(ChannelTabs.VIDEOS)).findFirst();
                out = new Listing(info.getName(), tab.isEmpty() ? List.of()
                        : items(ChannelTabInfo.getInfo(ServiceList.YouTube, tab.get()).getRelatedItems(), 30));
            }
            if (LISTS.size() > 100) LISTS.clear();
            LISTS.put(url, new Cached<>(System.currentTimeMillis() + 900_000, out));
            return out;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    // robot check: only reports it, does not get around it
    static IOException failure(Exception e) {
        if (e instanceof SignInConfirmNotBotException || e instanceof ReCaptchaException) return new IOException(BLOQUEIO);
        var m = String.valueOf(e.getMessage());
        return new IOException(Msg.of("youtube_failed", "YouTube failed: {err}", "err", m.substring(0, Math.min(180, m.length()))));
    }

    private static final class Http extends Downloader {
        private final HttpClient client = HttpClient.newBuilder().followRedirects(HttpClient.Redirect.NORMAL)
                .connectTimeout(Duration.ofSeconds(10)).build();

        @Override
        public Response execute(Request r) throws IOException, ReCaptchaException {
            var body = r.dataToSend();
            var b = HttpRequest.newBuilder(URI.create(r.url())).timeout(Duration.ofSeconds(30))
                    .method(r.httpMethod(), body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofByteArray(body))
                    .setHeader("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:128.0) Gecko/20100101 Firefox/128.0");
            r.headers().forEach((name, values) -> {
                for (int i = 0; i < values.size(); i++) {
                    if (i == 0) b.setHeader(name, values.get(i));
                    else b.header(name, values.get(i));
                }
            });
            try {
                var res = client.send(b.build(), HttpResponse.BodyHandlers.ofString());
                if (res.statusCode() == 429) throw new ReCaptchaException("429", r.url());
                return new Response(res.statusCode(), "", res.headers().map(), res.body(), res.uri().toString());
            } catch (InterruptedException e) {
                throw new IOException(e);
            }
        }
    }
}
