package dev.mapree.nexusrelay;

import org.schabi.newpipe.extractor.Image;
import org.schabi.newpipe.extractor.InfoItem;
import org.schabi.newpipe.extractor.Page;
import org.schabi.newpipe.extractor.ServiceList;
import org.schabi.newpipe.extractor.channel.ChannelInfo;
import org.schabi.newpipe.extractor.channel.tabs.*;
import org.schabi.newpipe.extractor.exceptions.*;
import org.schabi.newpipe.extractor.playlist.PlaylistInfo;
import org.schabi.newpipe.extractor.search.SearchExtractor;
import org.schabi.newpipe.extractor.stream.*;

import java.io.IOException;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Pattern;

/** SoundCloud through NewPipeExtractor. Only accepts paths of the site: never an address chosen by the player. */
final class SoundCloud {
    private static final String SITE = "https://soundcloud.com/", NAME = "[0-9a-z_-]{1,200}";
    /** artist/track */
    static final Pattern TRACK = Pattern.compile(NAME + "/(?!(?:tracks|albums|sets|reposts|followers|following|likes|comments|popular-tracks)$)" + NAME);
    /** artist or artist/sets/name */
    static final Pattern LIST = Pattern.compile(NAME + "(?:/sets/" + NAME + ")?");
    private static final int MOST = 30; // tracks on the page of an artist or playlist
    // an address is signed for about the length of the track: a later opening asks for a new one
    private static final long FRESH = 60_000, PAGE = 900_000;

    record Track(Net net, String title, int duration, String url, boolean hls, String image) implements Clip {
        @Override
        public Media video(int[][] sizes, double start) {
            return null;
        }

        @Override
        public Media audio(double start) throws IOException {
            return Web.sound(net, url, hls, start);
        }

        @Override
        public byte[] cover() throws IOException {
            if (image == null) return null;
            try (var r = net.get(image, null, 0)) {
                return r.status() == 200 ? r.body().readNBytes(2 << 20) : null;
            }
        }
    }

    record Item(String id, String title, String channel, long seconds, String image) implements Relay.Card {
        @Override
        public String link() {
            return SITE + id;
        }
    }

    record Listing(String title, List<Item> items) {}

    private static final Map<String, YouTube.Cached<Track>> TRACKS = new ConcurrentHashMap<>();
    private static final Map<String, YouTube.Cached<Listing>> PAGES = new ConcurrentHashMap<>();

    static Track track(Net net, String path) throws IOException {
        var c = TRACKS.get(path);
        if (c != null && System.currentTimeMillis() < c.until()) return c.value();
        YouTube.init();
        try {
            var s = StreamInfo.getInfo(ServiceList.SoundCloud, SITE + path);
            // the extractor already leaves out the protected ones
            var sound = s.getAudioStreams().stream().filter(a -> a.isUrl() && a.getContent() != null)
                    .filter(a -> a.getDeliveryMethod() == DeliveryMethod.HLS || a.getDeliveryMethod() == DeliveryMethod.PROGRESSIVE_HTTP)
                    .max(Comparator.comparingInt(AudioStream::getAverageBitrate)).orElseThrow(SoundCloud::locked);
            var track = new Track(net, s.getName(), (int) s.getDuration(), sound.getContent(),
                    sound.getDeliveryMethod() == DeliveryMethod.HLS, image(s.getThumbnails(), "t500x500"));
            if (TRACKS.size() > 50) TRACKS.clear();
            TRACKS.put(path, new YouTube.Cached<>(System.currentTimeMillis() + FRESH, track));
            return track;
        } catch (ExtractionException e) {
            throw failure(e);
        }
    }

    static void forget(Track track) {
        TRACKS.values().removeIf(c -> c.value() == track);
    }

    private interface Read {
        Listing get() throws IOException, ExtractionException;
    }

    private static Listing page(String key, Read read) throws IOException {
        var c = PAGES.get(key);
        if (c != null && System.currentTimeMillis() < c.until()) return c.value();
        YouTube.init();
        Listing out;
        try {
            out = read.get();
        } catch (SearchExtractor.NothingFoundException e) {
            out = new Listing(null, List.of());
        } catch (ExtractionException e) {
            throw failure(e);
        }
        if (PAGES.size() > 100) PAGES.clear();
        PAGES.put(key, new YouTube.Cached<>(System.currentTimeMillis() + PAGE, out));
        return out;
    }

    static List<Item> trending() throws IOException {
        return page("trending", () -> {
            var chart = ServiceList.SoundCloud.getKioskList().getDefaultKioskExtractor();
            chart.fetchPage();
            return new Listing(null, items(chart.getInitialPage().getItems(), 12));
        }).items();
    }

    static List<Item> search(String q) throws IOException {
        return page("search " + q, () -> {
            var search = ServiceList.SoundCloud.getSearchExtractor(q, List.of("tracks"), "");
            search.fetchPage();
            return new Listing(null, items(search.getInitialPage().getItems(), 12));
        }).items();
    }

    /** the tracks of an artist or of a playlist */
    static Listing list(String path) throws IOException {
        return page("list " + path, () -> {
            if (path.contains("/")) {
                var info = PlaylistInfo.getInfo(ServiceList.SoundCloud, SITE + path);
                // only the first few come whole; the others are asked for a page at a time
                List<InfoItem> all = new ArrayList<>(info.getRelatedItems());
                var next = info.getNextPage();
                for (int i = 0; i < 3 && all.size() < MOST && Page.isValid(next); i++) {
                    var more = PlaylistInfo.getMoreItems(ServiceList.SoundCloud, SITE + path, next);
                    all.addAll(more.getItems());
                    next = more.getNextPage();
                }
                return new Listing(info.getName(), items(all, MOST));
            }
            var info = ChannelInfo.getInfo(ServiceList.SoundCloud, SITE + path);
            var tab = info.getTabs().stream().filter(t -> t.getContentFilters().contains(ChannelTabs.TRACKS)).findFirst();
            return new Listing(info.getName(), tab.isEmpty() ? List.of()
                    : items(ChannelTabInfo.getInfo(ServiceList.SoundCloud, tab.get()).getRelatedItems(), MOST));
        });
    }

    private static List<Item> items(List<? extends InfoItem> found, int n) {
        List<Item> out = new ArrayList<>();
        for (var x : found) {
            if (out.size() == n || !(x instanceof StreamInfoItem v)) continue;
            var path = path(v.getUrl());
            if (path != null) out.add(new Item(path, v.getName(), v.getUploaderName(), v.getDuration(), image(v.getThumbnails(), "t200x200")));
        }
        return out;
    }

    /** artist/track of an address of the site; null if it is not one */
    static String path(String url) {
        if (url == null || !url.startsWith(SITE)) return null;
        var path = url.substring(SITE.length()).replaceAll("[?#].*", "");
        return TRACK.matcher(path).matches() ? path : null;
    }

    private static String image(List<Image> all, String size) {
        return all.stream().map(Image::getUrl).filter(u -> u.contains(size)).findFirst().orElse(null);
    }

    private static ContentNotAvailableException locked() {
        return new ContentNotAvailableException("no open stream");
    }

    static IOException failure(Exception e) {
        if (e instanceof SoundCloudGoPlusContentException) return new IOException(Msg.of("soundcloud_subscription", "This track is only for SoundCloud subscribers"));
        if (e instanceof GeographicRestrictionException) return new IOException(Msg.of("soundcloud_region", "This track is not available in the server's country"));
        if (e instanceof ContentNotAvailableException || e instanceof StreamInfo.StreamExtractException) {
            return new IOException(Msg.of("soundcloud_protected", "This track only plays on SoundCloud itself"));
        }
        var m = String.valueOf(e.getMessage());
        return new IOException(Msg.of("soundcloud_failed", "SoundCloud failed: {err}", "err", m.substring(0, Math.min(180, m.length()))));
    }
}
