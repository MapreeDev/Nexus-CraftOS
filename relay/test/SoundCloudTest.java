package dev.mapree.nexusrelay;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.*;

import static dev.mapree.nexusrelay.RelayTest.check;
import static dev.mapree.nexusrelay.RelayTest.text;

/** SoundCloud without the network: addresses, pages, the cover and a clip that is only sound. */
final class SoundCloudTest {
    static void all(Path fix) throws Exception {
        paths();
        pages();
        cover();
        try (var site = new WebTest.Site()) {
            sound(site, fix);
        }
    }

    static void paths() {
        for (var good : new String[] {"artist/track", "a-b_1/some-track-2", "a/tracks-of-mine"}) check(SoundCloud.TRACK.matcher(good).matches(), "track " + good);
        for (var bad : new String[] {"", "artist", "artist/", "artist/sets", "artist/tracks", "a/b/c", "a/../b", "//evil.test", "a/b?c=1", "a@evil.test/b", "a/b#c", "A/b"})
            check(!SoundCloud.TRACK.matcher(bad).matches(), "track refused " + bad);
        for (var good : new String[] {"artist", "artist/sets/name-1"}) check(SoundCloud.LIST.matcher(good).matches(), "list " + good);
        for (var bad : new String[] {"", "artist/track", "artist/sets/", "artist/sets/a/b", "../x"}) check(!SoundCloud.LIST.matcher(bad).matches(), "list refused " + bad);
        check("a/b".equals(SoundCloud.path("https://soundcloud.com/a/b?in=x")), "path");
        for (var bad : new String[] {null, "https://evil.test/a/b", "https://soundcloud.com/a/sets/b", "https://soundcloud.com.evil.test/a/b"})
            check(SoundCloud.path(bad) == null, "path refused " + bad);
        var relay = new Relay();
        for (var bad : new String[] {"/open?sc=a&s=32x10", "/open?sc=http://x/y&s=32x10", "/open?sc=a/b&s=1x1", "/sc/list?p=a/b", "/sc/list"})
            check(relay.handle(bad).status() == 400, "400 " + bad);
        check(text(relay.handle("/sc/search?q=")).contains("[yt_nothing]"), "empty search");
    }

    static void pages() {
        var page = text(Relay.music("Lo-fi", Collections.singletonMap(null, List.of(
                new SoundCloud.Item("artist/track", "1<2", "me", 75, "https://i1.sndcdn.com/a-t200x200.jpg"), new SoundCloud.Item("a/b", "no cover", "me", 5, null)))));
        check(page.contains("href=\"https://soundcloud.com/artist/track\"") && page.contains("src=\"https://i1.sndcdn.com/a-t200x200.jpg\"")
                && page.contains("1&lt;2") && page.contains("me 1:15") && page.contains("browser:edit:sc "), page);
        check(page.split("<img").length == 2 && !page.contains("youtube"), page);
    }

    static void cover() throws Exception {
        // half red, half blue, square, on a wide screen: whole, centered, with bars at the sides
        var image = new BufferedImage(300, 300, BufferedImage.TYPE_INT_RGB);
        for (int y = 0; y < 300; y++) for (int x = 0; x < 300; x++) image.setRGB(x, y, x < 150 ? 0xFF0000 : 0x0000FF);
        var png = new ByteArrayOutputStream();
        ImageIO.write(image, "png", png);
        int w = 32, h = 10, W = w * 2;
        byte[] f = Cover.frame(png.toByteArray(), w, h);
        check(f.length == W * h * 3 * 3, "size of the frame");
        check(color(f, W, 5, 15) == 0x111111 && color(f, W, 58, 15) == 0x111111, "bars");
        check(color(f, W, 20, 0) == 0xFF0000 && color(f, W, 45, 29) == 0x0000FF, "picture");
        for (var bad : new byte[][] {null, {}, "not an image".getBytes(StandardCharsets.UTF_8)}) check(color(Cover.frame(bad, w, h), W, 32, 15) == 0x111111, "no image");
    }

    private static int color(byte[] f, int W, int x, int y) {
        int at = (y * W + x) * 3;
        return (f[at] & 255) << 16 | (f[at + 1] & 255) << 8 | f[at + 2] & 255;
    }

    /** seconds of sound and pieces until the end; every piece has a still picture */
    static double play(Clip clip, int start) throws Exception {
        var s = new Session(clip, new int[][] {{32, 10}, {8, 3}}, start, new Tone("normal"));
        long sound = 0;
        for (int k = 0; ; k++) {
            var r = s.get(k);
            if (r.status() == 410) break;
            check(r.status() == 200, text(r));
            var head = new String(r.body(), 0, 60, StandardCharsets.ISO_8859_1).split("\n")[0];
            var n = Arrays.stream(head.split(" ")).mapToInt(Integer::parseInt).toArray();
            check(n[1] == 1 && n[0] == (n[3] + 5999) / 6000, "one frame per second of sound: " + head);
            check(n[4] == 48 + n[0] * 32 * 10 * 3 && n[5] == 48 + n[0] * 8 * 3 * 3, "blocks: " + head);
            check(r.body().length == head.length() + 1 + n[3] + n[4] + n[5], "size: " + head);
            sound += n[3];
        }
        s.close();
        return sound / 6000.0;
    }

    static void sound(WebTest.Site site, Path fix) throws Exception {
        for (var f : new String[] {"ts0.ts", "ts1.ts"}) site.files.put("/" + f, Files.readAllBytes(fix.resolve("web").resolve(f)));
        site.files.put("/clip.mp4", Files.readAllBytes(fix.resolve("clip.mp4")));
        site.put("/m.m3u8", "#EXTM3U\n#EXTINF:2.0,\nts0.ts\n#EXTINF:2.0,\nts1.ts\n#EXT-X-ENDLIST\n");
        var net = WebTest.net();
        // a cover that does not come does not stop the music
        var list = new SoundCloud.Track(net, "music", 4, site.url("/m.m3u8"), true, site.url("/none.jpg"));
        double all = play(list, 0), rest = play(list, 2);
        check(Math.abs(all - 4) < 0.3 && Math.abs(rest - 2) < 0.3, "HLS: " + all + " and from 2 s " + rest);
        // entered well inside a segment: all that comes before the requested second is left out
        site.files.put("/init.mp4", Files.readAllBytes(fix.resolve("web/init.mp4")));
        var whole = new ByteArrayOutputStream();
        for (var f : new String[] {"f0.m4s", "f1.m4s"}) whole.write(Files.readAllBytes(fix.resolve("web").resolve(f)));
        site.files.put("/whole.m4s", whole.toByteArray());
        site.put("/f.m3u8", "#EXTM3U\n#EXT-X-MAP:URI=\"init.mp4\"\n#EXTINF:4.0,\nwhole.m4s\n#EXT-X-ENDLIST\n");
        var one = new SoundCloud.Track(net, "music", 4, site.url("/f.m3u8"), true, null);
        double full = play(one, 0), middle = play(one, 3);
        check(full > 3.8 && Math.abs(full - 3 - middle) < 0.1, "from 3 s of " + full + ": " + middle);
        double file = play(new SoundCloud.Track(net, "music", 2, site.url("/clip.mp4"), false, null), 0);
        check(Math.abs(file - 2) < 0.2, "file: " + file);
    }
}
