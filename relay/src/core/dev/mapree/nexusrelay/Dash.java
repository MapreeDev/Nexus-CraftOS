package dev.mapree.nexusrelay;

import org.w3c.dom.Element;
import org.xml.sax.SAXException;
import org.xml.sax.helpers.DefaultHandler;

import javax.xml.parsers.DocumentBuilderFactory;
import javax.xml.parsers.ParserConfigurationException;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.*;
import java.util.regex.Pattern;

/**
 * A simple DASH manifest (.mpd): one period, no DRM, not live, using SegmentTemplate (with or without a
 * timeline), SegmentList or one file per BaseURL. It becomes what an HLS playlist is: segments in a row.
 */
record Dash(Track video, Track audio, int seconds) {
    /** segments (list) or one whole file (file) */
    record Track(Hls.Playlist list, URI file) {}

    private static final int SEGMENTS = 5000;
    private static final Pattern VARIABLE = Pattern.compile("\\$(RepresentationID|Number|Time|Bandwidth|)(?:%0(\\d)d)?\\$");

    static Dash parse(byte[] text, URI base) throws IOException {
        var mpd = xml(text);
        if (!mpd.getLocalName().equals("MPD")) throw broken();
        if (mpd.getAttribute("type").equals("dynamic")) throw new IOException(Msg.of("dash_live_unsupported", "Live DASH streams are not supported: the relay only follows HLS ones"));
        if (mpd.getElementsByTagNameNS("*", "ContentProtection").getLength() > 0) throw new IOException(Hls.DRM);
        var periods = children(mpd, "Period");
        if (periods.size() != 1) throw new IOException(periods.isEmpty() ? Msg.of("manifest_empty", "The video manifest is empty") : Msg.of("manifest_multi_period", "The manifest has several periods: I do not know how to play it"));
        var period = periods.get(0);
        double total = duration(mpd.getAttribute("mediaPresentationDuration").isEmpty() ? period.getAttribute("duration")
                : mpd.getAttribute("mediaPresentationDuration"));

        List<List<Element>> pictures = new ArrayList<>(), sounds = new ArrayList<>(); // {period, adaptation set, representation}
        for (var set : children(period, "AdaptationSet")) {
            var found = new ArrayList<List<Element>>();
            for (var one : children(set, "Representation")) found.add(List.of(period, set, one));
            if (found.isEmpty()) continue;
            var type = set.getAttribute("contentType") + " " + attribute(found.get(0), "mimeType");
            if (type.contains("video")) pictures.addAll(found);
            else if (type.contains("audio") && sounds.isEmpty()) sounds.addAll(found); // the first language
        }
        var root = resolve(base, mpd);
        var video = pick(pictures);
        // the lowest bitrate that still sounds fine (the in-game speaker plays 48 kbit/s)
        Comparator<List<Element>> rate = Comparator.comparingLong(r -> number(attribute(r, "bandwidth")));
        var audio = sounds.stream().filter(r -> number(attribute(r, "bandwidth")) >= 48_000).min(rate)
                .or(() -> sounds.stream().max(rate)).orElse(null);
        var picture = track(video, root, total);
        var sound = audio == null ? null : track(audio, root, total);
        double seconds = total > 0 || picture.list == null ? total : picture.list.seconds();
        return new Dash(picture, sound, (int) Math.round(seconds));
    }

    // as in HLS: the smallest one that fills the largest screen; no av1, the natives can't decode it
    private static List<Element> pick(List<List<Element>> all) throws IOException {
        var usable = all.stream().filter(r -> !attribute(r, "codecs").contains("av01")).toList();
        Comparator<List<Element>> small = Comparator.<List<Element>>comparingLong(r -> number(attribute(r, "height")))
                .thenComparingLong(r -> number(attribute(r, "bandwidth")));
        return usable.stream().filter(r -> number(attribute(r, "height")) >= 240).min(small)
                .or(() -> usable.stream().max(small))
                .orElseThrow(() -> new IOException(Msg.of("no_playable_variant", "No version of this video that I know how to play")));
    }

    private static Track track(List<Element> levels, URI root, double total) throws IOException {
        var base = root;
        for (var level : levels) base = resolve(base, level);
        var template = merged(levels, "SegmentTemplate");
        var list = merged(levels, "SegmentList");
        List<Hls.Part> parts = new ArrayList<>();
        Hls.Part init = null;
        if (template != null) {
            var values = Map.of("RepresentationID", attribute(levels, "id"), "Bandwidth", attribute(levels, "bandwidth"), "", "$");
            var media = template.attributes.getOrDefault("media", "");
            long scale = Math.max(1, number(template.attributes.getOrDefault("timescale", "1")));
            long number = number(template.attributes.getOrDefault("startNumber", "1"));
            var first = template.attributes.get("initialization");
            if (first != null) init = part(base, fill(first, values, 0, 0), "", 0);
            for (var s : times(template, scale, total)) {
                parts.add(part(base, fill(media, values, number++, s[0]), "", s[1] / (double) scale));
            }
        } else if (list != null) {
            long scale = Math.max(1, number(list.attributes.getOrDefault("timescale", "1")));
            double each = number(list.attributes.getOrDefault("duration", "0")) / (double) scale;
            for (var i : list.all("Initialization")) init = part(base, i.getAttribute("sourceURL"), i.getAttribute("range"), 0);
            var urls = list.all("SegmentURL");
            if (urls.size() > SEGMENTS) throw new IOException(Msg.of("video_too_long", "The video is too long"));
            for (var u : urls) {
                parts.add(part(base, u.getAttribute("media"), u.getAttribute("mediaRange"), each > 0 ? each : total / urls.size()));
            }
        } else {
            if (base.equals(root)) throw broken();
            return new Track(null, base);
        }
        if (parts.isEmpty()) throw new IOException(Msg.of("manifest_no_segments", "The video manifest has no segments"));
        return new Track(new Hls.Playlist(List.of(), Map.of(), parts, init, false, 0, 0), null);
    }

    /** {start, duration} of each template segment, in the template's timescale */
    private static List<long[]> times(Segments template, long scale, double total) throws IOException {
        var out = new ArrayList<long[]>();
        var timeline = template.all("SegmentTimeline");
        long end = (long) (total * scale);
        if (!timeline.isEmpty()) {
            long time = 0;
            var entries = children(timeline.get(0), "S");
            for (int i = 0; i < entries.size(); i++) {
                var s = entries.get(i);
                if (s.hasAttribute("t")) time = number(s.getAttribute("t"));
                long d = number(s.getAttribute("d")), repeat = s.hasAttribute("r") ? number(s.getAttribute("r")) : 0;
                if (d <= 0) throw broken();
                if (repeat < 0) { // repeats until the next S or the end
                    long until = i + 1 < entries.size() ? number(entries.get(i + 1).getAttribute("t")) : end;
                    repeat = Math.max(0, (until - time + d - 1) / d - 1);
                }
                if (repeat >= SEGMENTS - out.size()) throw new IOException(Msg.of("video_too_long", "The video is too long"));
                for (long k = 0; k <= repeat; k++, time += d) out.add(new long[] {time, d});
            }
        } else {
            long d = number(template.attributes.getOrDefault("duration", "0"));
            if (d <= 0 || end <= 0) throw broken();
            if (end / d >= SEGMENTS) throw new IOException(Msg.of("video_too_long", "The video is too long"));
            for (long time = 0; time < end; time += d) out.add(new long[] {time, Math.min(d, end - time)});
        }
        return out;
    }

    private static String fill(String template, Map<String, String> values, long number, long time) throws IOException {
        var m = VARIABLE.matcher(template);
        var out = new StringBuilder();
        while (m.find()) {
            var name = m.group(1);
            var value = name.equals("Number") ? Long.toString(number) : name.equals("Time") ? Long.toString(time) : values.get(name);
            if (m.group(2) != null) value = "0".repeat(Math.max(0, m.group(2).charAt(0) - '0' - value.length())) + value;
            m.appendReplacement(out, java.util.regex.Matcher.quoteReplacement(value));
        }
        m.appendTail(out);
        if (out.length() > 4096) throw broken();
        return out.toString();
    }

    // range "a-b" (empty: the whole file); empty ref: the BaseURL itself
    private static Hls.Part part(URI base, String ref, String range, double seconds) throws IOException {
        long offset = -1, length = -1;
        if (!range.isEmpty()) {
            var ends = range.split("-");
            if (ends.length != 2) throw broken();
            offset = number(ends[0]);
            length = number(ends[1]) - offset + 1;
            if (offset < 0 || length <= 0) throw broken();
        }
        return new Hls.Part(ref.isEmpty() ? base : Hls.at(base, ref), offset, length, null, null, seconds);
    }

    /** a SegmentTemplate or SegmentList: attributes and children inherited from period, set and representation */
    private record Segments(Map<String, String> attributes, List<Element> levels) {
        List<Element> all(String name) {
            for (int i = levels.size() - 1; i >= 0; i--) {
                var found = children(levels.get(i), name);
                if (!found.isEmpty()) return found;
            }
            return List.of();
        }
    }

    private static Segments merged(List<Element> levels, String name) {
        var attributes = new HashMap<String, String>();
        var found = new ArrayList<Element>();
        for (var level : levels) {
            for (var e : children(level, name)) {
                found.add(e);
                var a = e.getAttributes();
                for (int i = 0; i < a.getLength(); i++) attributes.put(a.item(i).getNodeName(), a.item(i).getNodeValue());
            }
        }
        return found.isEmpty() ? null : new Segments(attributes, found);
    }

    // the representation's attribute or, when it has none, the set's
    private static String attribute(List<Element> levels, String name) {
        var own = levels.get(2).getAttribute(name);
        return own.isEmpty() ? levels.get(1).getAttribute(name) : own;
    }

    private static URI resolve(URI base, Element level) throws IOException {
        var urls = children(level, "BaseURL");
        return urls.isEmpty() ? base : Hls.at(base, urls.get(0).getTextContent());
    }

    private static List<Element> children(Element parent, String name) {
        var out = new ArrayList<Element>();
        for (var n = parent.getFirstChild(); n != null; n = n.getNextSibling()) {
            if (n instanceof Element e && name.equals(e.getLocalName())) out.add(e);
        }
        return out;
    }

    private static long number(String s) {
        try {
            return s.isEmpty() ? 0 : Long.parseLong(s.strip());
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    private static double duration(String s) throws IOException {
        if (s.isEmpty()) return 0;
        try {
            return Duration.parse(s).toMillis() / 1000.0;
        } catch (RuntimeException e) {
            throw broken();
        }
    }

    // no DTD: no external entities (reading files, opening URLs) and no unbounded expansion
    private static Element xml(byte[] text) throws IOException {
        try {
            var factory = DocumentBuilderFactory.newInstance();
            factory.setNamespaceAware(true);
            factory.setFeature("http://apache.org/xml/features/disallow-doctype-decl", true);
            var builder = factory.newDocumentBuilder();
            builder.setErrorHandler(new DefaultHandler()); // the default one prints to the console
            return builder.parse(new ByteArrayInputStream(text)).getDocumentElement();
        } catch (ParserConfigurationException | SAXException e) {
            throw broken();
        }
    }

    private static IOException broken() {
        return new IOException(Msg.of("manifest_malformed", "The video manifest makes no sense"));
    }
}
