package dev.mapree.nexusrelay;

import javax.crypto.Cipher;
import javax.crypto.CipherInputStream;
import javax.crypto.spec.IvParameterSpec;
import javax.crypto.spec.SecretKeySpec;
import java.io.*;
import java.net.URI;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.util.*;

/** Video de um endereco qualquer: arquivo (MP4, WebM...), HLS ou DASH, lido em fluxo pela guarda de rede. */
final class Web {
    private static final int PLAYLIST = 2 << 20, TRIES = 3, LONGEST = 6 * 3600;
    static int piece = 2 << 20; // arquivo pedido em pedacos: ha servidor que entrega o arquivo inteiro no ritmo do video, e a largada demora
    private static final long SKIP = 512 << 10, PROBE_MILLIS = 30_000;
    private static final int EDGE = 3; // ao vivo: entra nos ultimos segmentos (RFC 8216, 6.3.3)
    static long stallMillis = 20_000; // ao vivo: sem segmento novo por isto (ou 3 duracoes), acabou

    /** abre o endereco e confere que e um video tocavel */
    static Clip open(Net net, String url, String page) throws IOException {
        long limit = System.currentTimeMillis() + PROBE_MILLIS;
        URI uri;
        try (var r = answered(net, url, page, 0)) {
            uri = r.uri();
            var in = r.body();
            var head = in.readNBytes(7);
            var start = new String(head, StandardCharsets.ISO_8859_1);
            if (start.equals("#EXTM3U")) return hls(net, playlist(head, in), uri, url, page, limit);
            // a DASH manifest: XML with <MPD near the start
            var more = new ByteArrayOutputStream();
            more.writeBytes(head);
            if (start.stripLeading().startsWith("<") || start.startsWith("\u00ef\u00bb\u00bf<")) more.writeBytes(in.readNBytes(1024));
            if (more.toString(StandardCharsets.ISO_8859_1).contains("<MPD")) {
                return dash(net, rest(more.toByteArray(), in), uri, url, page, limit);
            }
        }
        var title = title(uri);
        int duration;
        try (var probe = new Media(limited(new Progressive(net, url, page), limit), new int[0][], false, 0, null)) {
            duration = probe.check();
        }
        return new Clip() {
            @Override
            public String title() {
                return title;
            }

            @Override
            public int duration() {
                return duration;
            }

            @Override
            public Media video(int[][] sizes, double start) throws IOException {
                return new Media(new Progressive(net, url, page), sizes, true, start, null);
            }
        };
    }

    /** o video que o computador mandou do disco, ja na memoria: so arquivo, nada de lista que aponte para fora */
    static Clip file(byte[] data) throws IOException {
        int duration;
        try (var probe = new Media(limited(new Bytes(data), System.currentTimeMillis() + PROBE_MILLIS), new int[0][], false, 0, null)) {
            duration = probe.check();
        }
        return new Clip() {
            @Override
            public String title() {
                return "v\u00eddeo";
            }

            @Override
            public int duration() {
                return duration;
            }

            @Override
            public Media video(int[][] sizes, double start) throws IOException {
                return new Media(new Bytes(data), sizes, true, start, null);
            }
        };
    }

    private static final class Bytes implements Source {
        private final byte[] data;
        private int pos;

        Bytes(byte[] data) {
            this.data = data;
        }

        @Override
        public int read(byte[] b, int len) {
            if (pos >= data.length) return -1;
            int n = Math.min(len, data.length - pos);
            System.arraycopy(data, pos, b, 0, n);
            pos += n;
            return n;
        }

        @Override
        public boolean seekable() {
            return true;
        }

        @Override
        public long seek(long to) {
            if (to < 0) return -1;
            pos = (int) Math.min(to, data.length);
            return to;
        }

        @Override
        public long size() {
            return data.length;
        }

        @Override
        public void close() {
        }
    }

    private static Clip hls(Net net, String text, URI uri, String url, String page, long limit) throws IOException {
        var list = Hls.parse(text, uri);
        URI sound = null, picture = uri;
        if (!list.variants().isEmpty()) {
            var variant = list.pick();
            sound = list.audios().get(variant.group());
            picture = variant.uri();
            list = media(net, picture, page);
        }
        var audio = sound == null ? null : new Track(media(net, sound, page), sound);
        var video = new Track(list, picture);
        return clip(net, video, audio, video.list().live() ? 0 : (int) Math.round(video.list().seconds()), url, page, limit);
    }

    private static Clip dash(Net net, byte[] text, URI uri, String url, String page, long limit) throws IOException {
        var mpd = Dash.parse(text, uri);
        var video = new Track(mpd.video().list(), mpd.video().file());
        var audio = mpd.audio() == null ? null : new Track(mpd.audio().list(), mpd.audio().file());
        return clip(net, video, audio, mpd.seconds(), url, page, limit);
    }

    /** segments (list, re-read from at when live) or a single file (list null) */
    private record Track(Hls.Playlist list, URI at) {
        boolean live() {
            return list != null && list.live();
        }
    }

    private static Clip clip(Net net, Track video, Track audio, int seconds, String url, String page, long limit) throws IOException {
        if (seconds > LONGEST) throw new IOException("V\u00eddeo longo demais (mais de 6 horas)");
        Source first = video.list() == null ? new Progressive(net, video.at().toString(), page)
                : new Parts(net, video.list(), video.at(), edge(video.list()), page);
        int duration;
        try (var probe = new Media(limited(first, limit), new int[0][], false, 0, null)) {
            int said = probe.check();
            duration = video.list() == null && seconds == 0 ? said : seconds;
        }
        var title = title(Net.parse(url));
        return new Clip() {
            @Override
            public String title() {
                return title;
            }

            @Override
            public int duration() {
                return duration;
            }

            @Override
            public boolean live() {
                return video.live();
            }

            @Override
            public Media video(int[][] sizes, double start) throws IOException {
                return from(video, sizes, audio == null, start);
            }

            @Override
            public Media audio(double start) throws IOException {
                return audio == null ? null : from(audio, new int[0][], true, start);
            }

            // comeca no segmento do instante pedido: os anteriores nem sao baixados. Ao vivo, na borda
            private Media from(Track track, int[][] sizes, boolean withSound, double start) throws IOException {
                var list = track.list();
                if (list == null) return new Media(new Progressive(net, track.at().toString(), page), sizes, withSound, start, null);
                if (list.live()) {
                    // the playlist read on open may have moved on
                    var now = media(net, track.at(), page);
                    return new Media(new Parts(net, now, track.at(), edge(now), page), sizes, withSound, 0, null);
                }
                int first = 0;
                double before = 0;
                while (first < list.parts().size() - 1 && before + list.parts().get(first).seconds() <= start) {
                    before += list.parts().get(first++).seconds();
                }
                return new Media(new Parts(net, list, track.at(), first, page), sizes, withSound, start - before, null);
            }
        };
    }

    // o primeiro segmento a tocar: o comeco, ou perto da borda
    private static int edge(Hls.Playlist list) {
        return list.live() ? Math.max(0, list.parts().size() - EDGE) : 0;
    }

    private static Hls.Playlist media(Net net, URI uri, String page) throws IOException {
        try (var r = answered(net, uri.toString(), page, 0)) {
            var list = Hls.parse(playlist(new byte[0], r.body()), r.uri());
            if (list.parts().isEmpty()) throw new IOException("Lista de v\u00eddeo sem segmentos");
            return list;
        }
    }

    private static String playlist(byte[] head, InputStream in) throws IOException {
        return new String(rest(head, in), StandardCharsets.UTF_8);
    }

    private static byte[] rest(byte[] head, InputStream in) throws IOException {
        var more = in.readNBytes(PLAYLIST + 1);
        if (more.length > PLAYLIST) throw new IOException("Lista de v\u00eddeo grande demais");
        var all = Arrays.copyOf(head, head.length + more.length);
        System.arraycopy(more, 0, all, head.length, more.length);
        return all;
    }

    private static String title(URI uri) {
        var path = String.valueOf(uri.getRawPath());
        var name = path.substring(path.lastIndexOf('/') + 1);
        try {
            name = URLDecoder.decode(name, StandardCharsets.UTF_8);
        } catch (IllegalArgumentException e) {
            // fica como veio
        }
        name = name.replaceAll("\\p{Cntrl}", " ");
        return name.isBlank() ? uri.getHost() : name.substring(0, Math.min(80, name.length()));
    }

    private static Net.Response answered(Net net, String url, String page, long from) throws IOException {
        return answered(net, url, page, from, -1);
    }

    private static Net.Response answered(Net net, String url, String page, long from, long to) throws IOException {
        var r = net.get(url, page, from, to);
        if (r.status() >= 400 && !(r.status() == 416 && from > 0)) {
            r.close();
            throw new IOException("O site recusou o v\u00eddeo (HTTP " + r.status() + ")");
        }
        return r;
    }

    /** a sondagem inteira tem prazo: um site que pinga byte a byte nao segura o pedido */
    private static Source limited(Source s, long limit) {
        return new Source() {
            @Override
            public int read(byte[] b, int len) throws IOException {
                if (System.currentTimeMillis() > limit) throw new IOException("O site demorou demais");
                return s.read(b, len);
            }

            @Override
            public boolean seekable() {
                return s.seekable();
            }

            @Override
            public long seek(long to) throws IOException {
                return s.seek(to);
            }

            @Override
            public long size() {
                return s.size();
            }

            @Override
            public void close() throws IOException {
                s.close();
            }
        };
    }

    /** arquivo unico: pula com Range e reconecta de onde parou */
    private static final class Progressive implements Source {
        private final Net net;
        private final String url, page;
        private Net.Response r;
        private long pos, size = -1, got;

        Progressive(Net net, String url, String page) {
            this.net = net;
            this.url = url;
            this.page = page;
        }

        private void connect() throws IOException {
            r = answered(net, url, page, pos, pos + piece - 1);
            if (r.status() == 416) return;
            var range = r.headers().getOrDefault("content-range", "");
            long total = r.status() == 206 ? Long.parseLong("0" + range.substring(range.indexOf('/') + 1).replaceAll("\\D", "")) : r.length();
            if (total > Net.MAX_BYTES) throw new IOException("V\u00eddeo grande demais (mais de 2 GB)");
            if (total > 0) size = total;
            if (r.status() != 206) r.body().skipNBytes(pos); // o servidor ignorou o Range
        }

        @Override
        public int read(byte[] b, int len) throws IOException {
            for (int tries = 1; ; tries++) {
                if (size >= 0 && pos >= size) return -1;
                try {
                    if (r == null) connect();
                    if (r.status() == 416) return -1;
                    int n = r.body().read(b, 0, len);
                    if (n < 0 && r.status() == 206 && pos < size && tries < TRIES) { // acabou so o pedaco
                        close();
                        continue;
                    }
                    if (n < 0) return -1;
                    pos += n;
                    got += n;
                    if (got > 2 * Net.MAX_BYTES) throw new IOException("V\u00eddeo grande demais");
                    return n;
                } catch (IOException e) {
                    close();
                    // a conexao parada numa pausa cai: pede de novo de onde estava
                    if (tries == TRIES || got == 0) throw e;
                }
            }
        }

        @Override
        public boolean seekable() {
            return true;
        }

        @Override
        public long seek(long to) throws IOException {
            if (to < 0) return -1;
            if (r != null && to > pos && to - pos <= SKIP) r.body().skipNBytes(to - pos);
            else if (to != pos) close();
            pos = to;
            return pos;
        }

        @Override
        public long size() {
            return size;
        }

        @Override
        public void close() throws IOException {
            if (r != null) r.close();
            r = null;
        }
    }

    /** os segmentos de uma lista HLS um atras do outro, como um arquivo so; ao vivo, a lista e relida */
    private static final class Parts implements Source {
        private final Net net;
        private Hls.Playlist list;
        private final URI at;
        private final long until = System.currentTimeMillis() + LONGEST * 1000L;
        private final String page;
        private final Map<URI, byte[]> keys = new HashMap<>();
        private int next;
        private Hls.Part part;
        private Net.Response r;
        private InputStream in;
        private long done, left, got;
        private boolean init, over; // over: a transmissao acabou; o FFmpeg pede de novo depois do fim

        Parts(Net net, Hls.Playlist list, URI at, int first, String page) {
            this.net = net;
            this.list = list;
            this.at = at;
            this.next = first;
            this.page = page;
            init = list.init() != null;
        }

        private byte[] key(URI uri) throws IOException {
            var key = keys.get(uri);
            if (key != null) return key;
            try (var k = answered(net, uri.toString(), page, 0)) {
                key = k.body().readNBytes(17);
            }
            if (key.length != 16) throw new IOException(Hls.DRM);
            if (keys.size() > 64) keys.clear();
            keys.put(uri, key);
            return key;
        }

        private void connect() throws IOException {
            long from = Math.max(0, part.offset());
            r = answered(net, part.uri().toString(), page, from);
            if (r.status() != 206) r.body().skipNBytes(from);
            in = r.body();
            if (part.key() != null) {
                try {
                    var cipher = Cipher.getInstance("AES/CBC/PKCS5Padding");
                    cipher.init(Cipher.DECRYPT_MODE, new SecretKeySpec(key(part.key()), "AES"), new IvParameterSpec(part.iv()));
                    in = new CipherInputStream(in, cipher);
                } catch (GeneralSecurityException e) {
                    throw new IOException("N\u00e3o consegui decifrar o segmento");
                }
            }
            in.skipNBytes(done); // retomada no meio do segmento
        }

        /** rele a lista ate aparecer um segmento novo; false: a transmissao acabou ou parou */
        private boolean more() throws IOException {
            long sequence = list.first() + next, limit = System.currentTimeMillis() + Math.max(stallMillis, (long) (3000 * list.target()));
            long pause = Math.max(200, Math.min(5000, (long) (500 * list.target())));
            while (!over && list.live() && System.currentTimeMillis() < limit && System.currentTimeMillis() < until) {
                try {
                    Thread.sleep(pause);
                    list = media(net, at, page);
                } catch (InterruptedException e) {
                    return false;
                } catch (IOException e) {
                    continue; // uma releitura que falhou: tenta de novo ate o prazo
                }
                // o que saiu da lista enquanto ninguem pedia fica para tras
                next = (int) Math.max(0, Math.min(list.parts().size(), sequence - list.first()));
                if (next < list.parts().size()) return true;
            }
            over = true;
            return false;
        }

        @Override
        public int read(byte[] b, int len) throws IOException {
            for (int tries = 1; ; ) {
                if (part == null) {
                    if (init) part = list.init();
                    else if (next < list.parts().size() || more()) part = list.parts().get(next++);
                    else return -1;
                    init = false;
                    done = 0;
                    left = part.length() < 0 ? Long.MAX_VALUE : part.length();
                }
                try {
                    if (in == null) connect();
                    int n = left == 0 ? -1 : in.read(b, 0, (int) Math.min(len, left));
                    if (n < 0) {
                        close();
                        part = null;
                        continue;
                    }
                    done += n;
                    left -= n;
                    got += n;
                    if (got > Net.MAX_BYTES) throw new IOException("V\u00eddeo grande demais");
                    if (n > 0) return n;
                } catch (IOException e) {
                    close();
                    if (tries++ == TRIES || done == 0) throw e;
                }
            }
        }

        @Override
        public void close() throws IOException {
            if (r != null) r.close();
            r = null;
            in = null;
        }
    }
}
