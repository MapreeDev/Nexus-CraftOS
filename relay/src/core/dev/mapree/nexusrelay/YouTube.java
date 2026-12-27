package dev.mapree.nexusrelay;

import org.schabi.newpipe.extractor.NewPipe;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.downloader.*;
import org.schabi.newpipe.extractor.exceptions.*;
import org.schabi.newpipe.extractor.localization.*;
import org.schabi.newpipe.extractor.stream.*;

import java.io.IOException;
import java.net.URI;
import java.net.http.*;
import java.time.Duration;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

/** YouTube pelo NewPipeExtractor. So aceita IDs: nunca um endereco escolhido pelo jogador. */
final class YouTube {
    static final String BLOQUEIO = "O YouTube pediu confirma\u00e7\u00e3o de que n\u00e3o \u00e9 um rob\u00f4. Tente de novo mais tarde.";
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

    record Item(String id, String title, String channel, long seconds) {}

    private record Cached<T>(long until, T value) {}

    // filmes abertos da Blender (CC BY), direto do site oficial: tocam mesmo com o YouTube recusando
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
    private static boolean ready;

    private static synchronized void init() {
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
                throw new IOException("O YouTube n\u00e3o ofereceu um formato que eu saiba tocar");
            }
            var info = new Info(s.getName(), (int) s.getDuration(), video, audio, null);
            if (VIDEOS.size() > 50) VIDEOS.clear();
            VIDEOS.put(id, new Cached<>(expires(video), info));
            return info;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    // o maior ate 360p, preferindo H.264 (o AV1 nao tem decodificador nos nativos)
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
            List<Item> out = new ArrayList<>();
            for (var x : search.getInitialPage().getItems()) {
                if (out.size() == n || !(x instanceof StreamInfoItem v)) continue;
                var m = Pattern.compile("[?&]v=([\\w-]{11})").matcher(v.getUrl());
                if (m.find()) out.add(new Item(m.group(1), v.getName(), v.getUploaderName(), v.getDuration()));
            }
            if (SEARCHES.size() > 100) SEARCHES.clear();
            SEARCHES.put(key, new Cached<>(System.currentTimeMillis() + 900_000, out));
            return out;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    // verificacao de robo: so avisa, sem contornar
    static IOException failure(Exception e) {
        if (e instanceof SignInConfirmNotBotException || e instanceof ReCaptchaException) return new IOException(BLOQUEIO);
        var m = String.valueOf(e.getMessage());
        return new IOException("O YouTube falhou: " + m.substring(0, Math.min(180, m.length())));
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
