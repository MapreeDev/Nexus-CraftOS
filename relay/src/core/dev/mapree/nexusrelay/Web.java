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

/** Video from any address: a file (MP4, WebM...), HLS or DASH, read as a stream through the network guard. */
final class Web {
    private static final int PLAYLIST = 2 << 20, TRIES = 3, LONGEST = 6 * 3600;
    static int piece = 2 << 20; // file requested in pieces: some servers send the whole file at the pace of the video, and the start would be slow
    private static final long SKIP = 512 << 10, PROBE_MILLIS = 30_000;
    private static final int EDGE = 3; // live: join the last segments (RFC 8216, 6.3.3)
    static long stallMillis = 20_000; // live: no new segment for this long (or 3 durations) means it is over

    /** opens the address and checks that it is a playable video */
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

    /** the video the computer sent from its disk, already in memory: only files, no playlist that points outside */
    static Clip file(byte[] data) throws IOException {
        int duration;
        try (var probe = new Media(limited(new Bytes(data), System.currentTimeMillis() + PROBE_MILLIS), new int[0][], false, 0, null)) {
            duration = probe.check();
        }
        return new Clip() {
            @Override
            public String title() {
                return "video";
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

    /** only the sound of an address the relay chose itself: an HLS list or a file */
    static Media sound(Net net, String url, boolean hls, double start) throws IOException {
        var uri = Net.parse(url);
        return from(net, new Track(hls ? media(net, uri, null) : null, uri), null, new int[0][], true, start);
    }

    // starts at the segment of the requested instant: earlier ones are not even downloaded. Live: at the edge
    private static Media from(Net net, Track track, String page, int[][] sizes, boolean withSound, double start) throws IOException {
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

    private static Clip clip(Net net, Track video, Track audio, int seconds, String url, String page, long limit) throws IOException {
        if (seconds > LONGEST) throw new IOException(Msg.of("video_too_long_6h", "The video is too long (over 6 hours)"));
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
                return from(net, video, page, sizes, audio == null, start);
            }

            @Override
            public Media audio(double start) throws IOException {
                return audio == null ? null : from(net, audio, page, new int[0][], true, start);
            }
        };
    }

    // the first segment to play: the start, or near the edge
    private static int edge(Hls.Playlist list) {
        return list.live() ? Math.max(0, list.parts().size() - EDGE) : 0;
    }

    private static Hls.Playlist media(Net net, URI uri, String page) throws IOException {
        try (var r = answered(net, uri.toString(), page, 0)) {
            var list = Hls.parse(playlist(new byte[0], r.body()), r.uri());
            if (list.parts().isEmpty()) throw new IOException(Msg.of("playlist_no_segments", "The video list has no segments"));
            return list;
        }
    }

    private static String playlist(byte[] head, InputStream in) throws IOException {
        return new String(rest(head, in), StandardCharsets.UTF_8);
    }

    private static byte[] rest(byte[] head, InputStream in) throws IOException {
        var more = in.readNBytes(PLAYLIST + 1);
        if (more.length > PLAYLIST) throw new IOException(Msg.of("playlist_too_big", "The video list is too big"));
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
            // keep it as it came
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
            throw new IOException(Msg.of("site_refused", "The site refused the video (HTTP {status})", "status", r.status()));
        }
        return r;
    }

    /** the whole probe has a deadline: a site that trickles byte by byte does not hold the request */
    private static Source limited(Source s, long limit) {
        return new Source() {
            @Override
            public int read(byte[] b, int len) throws IOException {
                if (System.currentTimeMillis() > limit) throw new IOException(Msg.of("site_too_slow", "The site took too long"));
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

    /** single file: skips with Range and reconnects from where it stopped */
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
            if (total > Net.MAX_BYTES) throw new IOException(Msg.of("video_too_big_2gb", "The video is too big (over 2 GB)"));
            if (total > 0) size = total;
            if (r.status() != 206) r.body().skipNBytes(pos); // the server ignored the Range
        }

        @Override
        public int read(byte[] b, int len) throws IOException {
            for (int tries = 1; ; tries++) {
                if (size >= 0 && pos >= size) return -1;
                try {
                    if (r == null) connect();
                    if (r.status() == 416) return -1;
                    int n = r.body().read(b, 0, len);
                    if (n < 0 && r.status() == 206 && pos < size && tries < TRIES) { // only the piece ended
                        close();
                        continue;
                    }
                    if (n < 0) return -1;
                    pos += n;
                    got += n;
                    if (got > 2 * Net.MAX_BYTES) throw new IOException(Msg.of("video_too_big", "The video is too big"));
                    return n;
                } catch (IOException e) {
                    close();
                    // a connection that stalls in a pause drops: ask again from where it was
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

    /** the segments of an HLS list one after another, as a single file; live: the list is read again */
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
        private boolean init, over; // over: the broadcast ended; FFmpeg asks again after the end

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
                    throw new IOException(Msg.of("segment_decrypt_failed", "Could not decrypt the segment"));
                }
            }
            in.skipNBytes(done); // resume in the middle of the segment
        }

        /** re-reads the list until a new segment appears; false: the broadcast ended or stopped */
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
                    continue; // a re-read that failed: try again until the deadline
                }
                // what left the list while nobody was asking is left behind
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
                    if (got > Net.MAX_BYTES) throw new IOException(Msg.of("video_too_big", "The video is too big"));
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
