package dev.mapree.nexusrelay;

import org.bytedeco.ffmpeg.avcodec.*;
import org.bytedeco.ffmpeg.avformat.*;
import org.bytedeco.ffmpeg.avutil.*;
import org.bytedeco.ffmpeg.swresample.SwrContext;
import org.bytedeco.ffmpeg.swscale.SwsContext;
import org.bytedeco.javacpp.*;

import java.io.IOException;
import java.util.*;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicLong;

import static org.bytedeco.ffmpeg.global.avcodec.*;
import static org.bytedeco.ffmpeg.global.avformat.*;
import static org.bytedeco.ffmpeg.global.avutil.*;
import static org.bytedeco.ffmpeg.global.swresample.*;
import static org.bytedeco.ffmpeg.global.swscale.*;

/**
 * An FFmpeg input: delivers video as RGB at 20 frames/s (one byte[] per
 * screen size) and/or PCM mono 48 kHz audio, from -1 to 1. No intermediate file.
 */
final class Media implements AutoCloseable {
    static final int FPS = 20, RATE = 48000;

    final ArrayDeque<byte[][]> frames = new ArrayDeque<>();
    final Pcm audio = new Pcm();
    boolean eof;

    private final AVFormatContext fmt = avformat_alloc_context();
    private final AVPacket packet = av_packet_alloc();
    private final AVFrame frame = av_frame_alloc();
    private AVCodecContext vdec, adec;
    private int vi = -1, ai = -1;
    private SwrContext swr;
    private final int[][] sizes;
    private final SwsContext[] sws;
    private double base;
    private final double lead; // how much may come before the requested point
    private boolean heard;     // some sound already went out
    private final Source source;
    private AVIOContext io;
    private LongPointer handle; // this input's key in the callbacks
    private IOException broken; // the source's error explains better than FFmpeg's
    private AVFrame held; // last frame, not emitted until the next one arrives
    private long next;    // next output frame

    static {
        av_log_set_level(AV_LOG_ERROR);
    }

    /** sizes: {width, height} in cells; empty = no video. A file, or an address the relay chose itself (YouTube). */
    Media(String url, int[][] sizes, boolean wantAudio, double start, String userAgent) throws IOException {
        this(url, null, sizes, wantAudio, start, userAgent);
    }

    /** address from the player: FFmpeg only reads what the source delivers */
    Media(Source source, int[][] sizes, boolean wantAudio, double start, String userAgent) throws IOException {
        this(null, source, sizes, wantAudio, start, userAgent);
    }

    private Media(String url, Source source, int[][] sizes, boolean wantAudio, double start, String userAgent) throws IOException {
        this.sizes = sizes;
        this.source = source;
        lead = start;
        sws = new SwsContext[sizes.length];
        var options = new AVDictionary(null);
        if (source != null) {
            custom();
            // no opening another address, and no format that points to another (playlists, concat, sdp...)
            av_dict_set(options, "protocol_whitelist", "none", 0);
            av_dict_set(options, "format_whitelist", "mov,matroska,mpegts,mpeg,aac,mp3,flv,avi,ogg,wav", 0);
        } else if (url.startsWith("http")) {
            av_dict_set(options, "protocol_whitelist", "http,https,tcp,tls,crypto", 0);
            av_dict_set(options, "reconnect", "1", 0);
            av_dict_set(options, "reconnect_streamed", "1", 0);
            av_dict_set(options, "reconnect_delay_max", "5", 0);
            av_dict_set(options, "rw_timeout", "20000000", 0);
            if (userAgent != null) av_dict_set(options, "user_agent", userAgent, 0);
        }
        try {
            check(avformat_open_input(fmt, url, null, options));
            check(avformat_find_stream_info(fmt, (PointerPointer<?>) null));
            if (sizes.length > 0) {
                vi = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, (AVCodec) null, 0);
                check(vi);
                vdec = decoder(vi);
            }
            if (wantAudio) {
                ai = av_find_best_stream(fmt, AVMEDIA_TYPE_AUDIO, -1, -1, (AVCodec) null, 0);
                if (ai >= 0) adec = decoder(ai);
            }
            long first = fmt.start_time() == AV_NOPTS_VALUE ? 0 : fmt.start_time();
            if (start > 0 && (source == null || source.seekable())) av_seek_frame(fmt, -1, first + (long) (start * AV_TIME_BASE), AVSEEK_FLAG_BACKWARD);
            base = first / (double) AV_TIME_BASE + start;
        } catch (IOException e) {
            close();
            throw broken != null ? broken : e;
        } finally {
            av_dict_free(options);
        }
    }

    // JavaCPP only has a few function pointers per class: one of each, shared by all inputs
    private static final Map<Long, Media> OPEN = new ConcurrentHashMap<>();
    private static final AtomicLong HANDLES = new AtomicLong();
    private static final Read_packet_Pointer_BytePointer_int READ = new Read_packet_Pointer_BytePointer_int() {
        @Override
        public int call(Pointer opaque, BytePointer to, int size) {
            var media = OPEN.get(new LongPointer(opaque).get());
            return media == null ? AVERROR_EIO() : media.read(to, size);
        }
    };
    private static final Seek_Pointer_long_int SEEK = new Seek_Pointer_long_int() {
        @Override
        public long call(Pointer opaque, long offset, int whence) {
            var media = OPEN.get(new LongPointer(opaque).get());
            if (media == null) return AVERROR_EIO();
            try {
                if ((whence & AVSEEK_SIZE) != 0) return media.source.size();
                return media.source.seek(offset); // AVIO only asks for absolute positions
            } catch (IOException e) {
                media.broken = e;
                return AVERROR_EIO();
            }
        }
    };
    private final byte[] chunk = new byte[1 << 15];

    private int read(BytePointer to, int size) {
        try {
            int n = source.read(chunk, Math.min(size, chunk.length));
            if (n < 0) return AVERROR_EOF;
            to.put(chunk, 0, n);
            return n;
        } catch (IOException e) {
            broken = e;
        } catch (RuntimeException e) {
            broken = new IOException(Msg.of("video_read_failed", "Could not read the video"));
        }
        return AVERROR_EIO();
    }

    private void custom() {
        long id = HANDLES.incrementAndGet();
        OPEN.put(id, this);
        handle = new LongPointer(1).put(id);
        io = avio_alloc_context(new BytePointer(av_malloc(1 << 15)), 1 << 15, 0, handle, READ, null, source.seekable() ? SEEK : null);
        fmt.pb(io);
        fmt.flags(fmt.flags() | AVFormatContext.AVFMT_FLAG_CUSTOM_IO);
    }

    /** checks it can play (has video, no DRM, reasonable size) and returns the duration in seconds */
    int check() throws IOException {
        int stream = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, (AVCodec) null, 0);
        if (stream < 0) throw new IOException(Msg.of("no_video_stream", "The address has no video"));
        var par = fmt.streams(stream).codecpar();
        if ((long) par.width() * par.height() > 1920 * 1088) throw new IOException(Msg.of("video_above_1080p", "The video is too big (above 1080p)"));
        for (int i = 0; i < 30 && av_read_frame(fmt, packet) >= 0; i++) {
            boolean locked = av_packet_get_side_data(packet, AV_PKT_DATA_ENCRYPTION_INFO, (SizeTPointer) null) != null;
            av_packet_unref(packet);
            if (locked) throw new IOException(Hls.DRM);
        }
        if (broken != null) throw broken;
        return fmt.duration() > 0 ? (int) Math.round(fmt.duration() / (double) AV_TIME_BASE) : 0;
    }

    private static void check(int code) throws IOException {
        if (code >= 0) return;
        byte[] msg = new byte[128];
        av_strerror(code, msg, msg.length);
        throw new IOException(Msg.of("video_failed", "Could not play the video ({err})", "err", new String(msg).trim()));
    }

    private AVCodecContext decoder(int stream) throws IOException {
        var par = fmt.streams(stream).codecpar();
        var codec = avcodec_find_decoder(par.codec_id());
        if (codec == null) throw new IOException(Msg.of("no_decoder", "This video format has no decoder"));
        var ctx = avcodec_alloc_context3(codec);
        check(avcodec_parameters_to_context(ctx, par));
        ctx.thread_count(2);
        check(avcodec_open2(ctx, codec, (AVDictionary) null));
        return ctx;
    }

    /** reads one packet; at the end it flushes the decoders and marks eof */
    void pump() throws IOException {
        if (eof) return;
        if (av_read_frame(fmt, packet) < 0) {
            if (vdec != null) decode(vdec, null, true);
            if (adec != null) decode(adec, null, false);
            if (held != null) emit();
            if (broken != null) throw broken;
            eof = true;
            return;
        }
        if (packet.stream_index() == vi) decode(vdec, packet, true);
        else if (packet.stream_index() == ai) decode(adec, packet, false);
        av_packet_unref(packet);
    }

    private void decode(AVCodecContext ctx, AVPacket p, boolean video) throws IOException {
        if (avcodec_send_packet(ctx, p) < 0) return; // broken packet: skip it
        while (avcodec_receive_frame(ctx, frame) >= 0) {
            long pts = frame.best_effort_timestamp();
            double t = pts == AV_NOPTS_VALUE ? -1 : pts * av_q2d(fmt.streams(video ? vi : ai).time_base()) - base;
            if (video) video(t);
            else sound(t);
            av_frame_unref(frame);
        }
    }

    // like the fps filter: each output frame is the last input frame up to that instant
    private void video(double t) throws IOException {
        if (t < -0.5 / FPS) return;
        long slot = Math.round(t * FPS);
        // the file's clock jumped (HLS discontinuity): carry on from where the output is
        if (held != null && (slot < next - FPS / 2 || slot > next + 5 * FPS)) {
            base += (slot - next - 1) / (double) FPS;
            slot = next + 1;
        }
        while (held != null && next < slot) emit();
        if (held != null) av_frame_free(held);
        held = av_frame_clone(frame);
    }

    private void emit() throws IOException {
        byte[][] out = new byte[sizes.length][];
        for (int i = 0; i < sizes.length; i++) out[i] = scale(i);
        frames.add(out);
        next++;
    }

    // scale down by area, keeping the aspect ratio, with black borders
    private byte[] scale(int i) throws IOException {
        int ow = sizes[i][0] * 2, oh = sizes[i][1] * 3, iw = held.width(), ih = held.height();
        int w = (int) Math.max(1, Math.min(ow, Math.round((double) oh * iw / ih)));
        int h = (int) Math.max(1, Math.min(oh, Math.round((double) ow * ih / iw)));
        sws[i] = sws_getCachedContext(sws[i], iw, ih, held.format(), w, h, AV_PIX_FMT_RGB24, SWS_AREA, null, null, (double[]) null);
        if (sws[i] == null) throw new IOException(Msg.of("resize_failed", "Could not resize the video"));
        if (held.colorspace() == AVCOL_SPC_BT709) {
            sws_setColorspaceDetails(sws[i], sws_getCoefficients(SWS_CS_ITU709), held.color_range() == AVCOL_RANGE_JPEG ? 1 : 0,
                    sws_getCoefficients(SWS_CS_DEFAULT), 1, 0, 1 << 16, 1 << 16);
        }
        int stride = (w * 3 + 63) / 64 * 64;
        var buffer = new BytePointer((long) stride * h + 64);
        var planes = new PointerPointer<>(4).put(0, buffer);
        var strides = new IntPointer(4).put(stride, 0, 0, 0);
        sws_scale(sws[i], held.data(), held.linesize(), 0, ih, planes, strides);
        byte[] out = new byte[ow * oh * 3];
        for (int y = 0; y < h; y++) {
            buffer.position((long) y * stride).get(out, ((y + (oh - h) / 2) * ow + (ow - w) / 2) * 3, w * 3);
        }
        buffer.position(0).close();
        planes.close();
        strides.close();
        return out;
    }

    private void sound(double t) throws IOException {
        int n = frame.nb_samples();
        // before the requested point; once the sound began, a clock that goes back is only a discontinuity
        boolean early = !heard && t < 0 && t >= -lead - 1;
        if (early && t + (double) n / frame.sample_rate() < 0) return;
        heard = true;
        if (swr == null) {
            var mono = new AVChannelLayout();
            av_channel_layout_default(mono, 1);
            swr = new SwrContext(null);
            check(swr_alloc_set_opts2(swr, mono, AV_SAMPLE_FMT_S16, RATE, frame.ch_layout(), frame.format(), frame.sample_rate(), 0, null));
            check(swr_init(swr));
        }
        int room = swr_get_out_samples(swr, n);
        var buffer = new BytePointer(2L * room);
        var out = new PointerPointer<>(1).put(0, buffer);
        int got = swr_convert(swr, out, room, frame.extended_data(), n);
        if (got > 0) {
            short[] pcm = new short[got];
            new ShortPointer(buffer).get(pcm);
            int skip = early ? (int) Math.min(got, -t * RATE) : 0;
            audio.write(pcm, skip, got - skip);
        }
        buffer.close();
        out.close();
    }

    @Override
    public void close() {
        if (held != null) av_frame_free(held);
        held = null;
        for (var s : sws) if (s != null) sws_freeContext(s);
        if (swr != null) swr_free(swr);
        if (vdec != null) avcodec_free_context(vdec);
        if (adec != null) avcodec_free_context(adec);
        av_frame_free(frame);
        av_packet_free(packet);
        if (!fmt.isNull()) avformat_close_input(fmt);
        if (io != null) {
            av_free(io.buffer());
            avio_context_free(io);
            io = null;
            OPEN.remove(handle.get());
            handle.close();
        }
        if (source != null) {
            try {
                source.close();
            } catch (IOException e) {
                // already closing
            }
        }
    }

    /** sample queue */
    static final class Pcm {
        private float[] data = new float[1 << 17];
        private int size;

        int size() {
            return size;
        }

        void write(short[] b, int off, int len) {
            if (size + len > data.length) data = Arrays.copyOf(data, Math.max(data.length * 2, size + len));
            for (int i = 0; i < len; i++) data[size + i] = b[off + i] / 32768f;
            size += len;
        }

        float[] take(int n) {
            float[] out = Arrays.copyOf(data, n);
            System.arraycopy(data, n, data, 0, size -= n);
            return out;
        }
    }
}
