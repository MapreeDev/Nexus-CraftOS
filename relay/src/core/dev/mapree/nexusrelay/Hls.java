package dev.mapree.nexusrelay;

import java.io.IOException;
import java.net.URI;
import java.util.*;
import java.util.regex.Pattern;

/** HLS playlists (.m3u8, RFC 8216): what the relay needs to join the segments into one stream. */
final class Hls {
    static final String DRM = Msg.of("drm_protected", "This video is protected (DRM): it cannot be played");
    private static final int SEGMENTS = 5000;
    private static final Pattern ATTR = Pattern.compile("([A-Z0-9-]+)=(\"[^\"]*\"|[^,]*)");

    /** offset and length -1: the whole file; key null: not encrypted */
    record Part(URI uri, long offset, long length, URI key, byte[] iv, double seconds) {}

    record Variant(URI uri, int height, long bandwidth, String codecs, String group) {}

    /** live: no end yet; first: the number of the first segment; target: the duration of one segment */
    record Playlist(List<Variant> variants, Map<String, URI> audios, List<Part> parts, Part init, boolean live, long first, double target) {
        /** the smallest variant that still fills the largest screen (243 dots high) */
        Variant pick() throws IOException {
            var usable = variants.stream().filter(v -> !v.codecs().contains("av01")).toList(); // the natives have no AV1 decoder
            Comparator<Variant> small = Comparator.comparingInt(Variant::height).thenComparingLong(Variant::bandwidth);
            return usable.stream().filter(v -> v.height() >= 240).min(small)
                    .or(() -> usable.stream().max(small))
                    .orElseThrow(() -> new IOException(Msg.of("no_playable_variant", "No version of this video that I know how to play")));
        }

        double seconds() {
            return parts.stream().mapToDouble(Part::seconds).sum();
        }
    }

    private static Map<String, String> attributes(String line) {
        Map<String, String> out = new HashMap<>();
        var m = ATTR.matcher(line.substring(line.indexOf(':') + 1));
        while (m.find()) out.put(m.group(1), m.group(2).replace("\"", ""));
        return out;
    }

    // the result goes through the same scheme rule as any address
    static URI at(URI base, String ref) throws IOException {
        try {
            return Net.parse(base.resolve(ref.strip().replace(" ", "%20")).toString());
        } catch (IllegalArgumentException e) {
            throw new IOException(Msg.of("playlist_address_refused", "Address not accepted in the video list"));
        }
    }

    static Playlist parse(String text, URI base) throws IOException {
        if (!text.startsWith("#EXTM3U")) throw new IOException(Msg.of("playlist_malformed", "The video list makes no sense"));
        List<Variant> variants = new ArrayList<>();
        Map<String, URI> audios = new HashMap<>();
        List<Part> parts = new ArrayList<>();
        Part init = null;
        Map<String, String> stream = null;
        double seconds = -1;
        long offset = -1, length = -1, next = 0, sequence = 0, first = 0;
        double target = 0;
        URI key = null;
        String iv = null;
        boolean ended = false;
        for (var raw : text.split("\n")) {
            var line = raw.strip();
            if (line.startsWith("#EXT-X-KEY:") || line.startsWith("#EXT-X-SESSION-KEY:")) {
                var a = attributes(line);
                var method = a.getOrDefault("METHOD", "NONE");
                if (method.equals("NONE")) key = null;
                else if (!method.equals("AES-128") || !a.getOrDefault("KEYFORMAT", "identity").equals("identity")) throw new IOException(DRM);
                else if (line.startsWith("#EXT-X-KEY:")) {
                    key = at(base, a.getOrDefault("URI", ""));
                    iv = a.get("IV");
                }
            } else if (line.startsWith("#EXT-X-STREAM-INF:")) {
                stream = attributes(line);
            } else if (line.startsWith("#EXT-X-MEDIA:")) {
                var a = attributes(line);
                if ("AUDIO".equals(a.get("TYPE")) && a.containsKey("URI")
                        && (a.getOrDefault("DEFAULT", "NO").equals("YES") || !audios.containsKey(a.get("GROUP-ID")))) {
                    audios.put(a.get("GROUP-ID"), at(base, a.get("URI")));
                }
            } else if (line.startsWith("#EXT-X-MAP:")) {
                var a = attributes(line);
                var range = a.containsKey("BYTERANGE") ? a.get("BYTERANGE").split("@") : null;
                var map = new Part(at(base, a.getOrDefault("URI", "")), range == null || range.length < 2 ? (range == null ? -1 : 0) : number(range[1]),
                        range == null ? -1 : number(range[0]), key, iv(iv, sequence), 0);
                if (init != null && !init.uri().equals(map.uri())) throw new IOException(Msg.of("playlist_format_changes", "The video list changes format in the middle"));
                init = map;
            } else if (line.startsWith("#EXT-X-MEDIA-SEQUENCE:")) {
                sequence = first = number(line.substring(22));
            } else if (line.startsWith("#EXT-X-TARGETDURATION:")) {
                target = Math.min(60, number(line.substring(22)));
            } else if (line.startsWith("#EXT-X-BYTERANGE:")) {
                var range = line.substring(17).split("@");
                length = number(range[0]);
                offset = range.length > 1 ? number(range[1]) : next;
            } else if (line.startsWith("#EXTINF:")) {
                try {
                    seconds = Math.max(0, Math.min(3600, Double.parseDouble(line.substring(8).split(",")[0])));
                } catch (NumberFormatException e) {
                    throw new IOException(Msg.of("playlist_malformed", "The video list makes no sense"));
                }
            } else if (line.equals("#EXT-X-ENDLIST")) {
                ended = true;
            } else if (!line.isEmpty() && !line.startsWith("#")) {
                if (stream != null) {
                    var size = stream.getOrDefault("RESOLUTION", "0x0").split("x");
                    variants.add(new Variant(at(base, line), size.length > 1 ? (int) number(size[1]) : 0,
                            number(stream.getOrDefault("BANDWIDTH", "0")), stream.getOrDefault("CODECS", ""), stream.get("AUDIO")));
                    stream = null;
                } else if (seconds >= 0) {
                    if (parts.size() == SEGMENTS) throw new IOException(Msg.of("video_too_long", "The video is too long"));
                    parts.add(new Part(at(base, line), offset, length, key, iv(iv, sequence++), seconds));
                    next = offset < 0 ? 0 : offset + length;
                    offset = length = -1;
                    seconds = -1;
                }
            }
        }
        if (variants.isEmpty() && parts.isEmpty()) throw new IOException(Msg.of("playlist_empty", "The video list is empty"));
        return new Playlist(variants, audios, parts, init, !parts.isEmpty() && !ended, first, target);
    }

    private static long number(String s) throws IOException {
        try {
            return Long.parseLong(s.strip());
        } catch (NumberFormatException e) {
            throw new IOException(Msg.of("playlist_malformed", "The video list makes no sense"));
        }
    }

    // without an IV in the list, the segment sequence number is used
    private static byte[] iv(String text, long sequence) throws IOException {
        var out = new byte[16];
        try {
            var value = text == null ? java.math.BigInteger.valueOf(sequence) : new java.math.BigInteger(text.substring(2), 16);
            var b = value.toByteArray();
            int n = Math.min(16, b.length);
            System.arraycopy(b, b.length - n, out, 16 - n, n);
            return out;
        } catch (NumberFormatException | IndexOutOfBoundsException e) {
            throw new IOException(Msg.of("playlist_malformed", "The video list makes no sense"));
        }
    }
}
