package dev.mapree.nexusrelay;

import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.function.Predicate;

/**
 * The only network path for addresses that come from the player. Only http and https; the name is resolved here,
 * every address is checked and the connection goes to the checked IP (DNS gets no second chance).
 * Each redirect goes through the same check.
 */
final class Net {
    static final long MAX_BYTES = 2L << 30;
    private static final int REDIRECTS = 5, HEADERS = 32 << 10;

    interface Resolver {
        InetAddress[] resolve(String host) throws UnknownHostException;
    }

    record Response(int status, Map<String, String> headers, InputStream body, URI uri, Socket socket) implements Closeable {
        long length() {
            return Long.parseLong(headers.getOrDefault("content-length", "-1").strip());
        }

        @Override
        public void close() throws IOException {
            socket.close();
        }
    }

    private final Resolver resolver;
    private final Predicate<InetAddress> allowed;

    Net() {
        this(InetAddress::getAllByName, Net::isPublic);
    }

    /** only for the tests, which need a local server: nothing outside the package changes the rule */
    Net(Resolver resolver, Predicate<InetAddress> allowed) {
        this.resolver = resolver;
        this.allowed = allowed;
    }

    /** internet address: not loopback, private networks, link-local, cloud metadata or reserved */
    static boolean isPublic(InetAddress address) {
        byte[] b = address.getAddress();
        int a = b[0] & 255, c = b[1] & 255, d = b[2] & 255;
        if (address instanceof Inet4Address) {
            return !(a == 0 || a == 10 || a == 127 || a >= 224
                    || a == 100 && c >= 64 && c < 128 // CGNAT (and the Alibaba metadata)
                    || a == 169 && c == 254 // link-local and metadata
                    || a == 172 && c >= 16 && c < 32
                    || a == 192 && (c == 168 || c == 0 && (d == 0 || d == 2) || c == 88 && d == 99)
                    || a == 198 && (c == 18 || c == 19 || c == 51 && d == 100)
                    || a == 203 && c == 0 && d == 113
                    || a == 168 && c == 63 && d == 129 && (b[3] & 255) == 16); // Azure metadata
        }
        // IPv6: only global unicast, minus the tunnels that carry an IPv4 and the documentation
        return (a & 0xE0) == 0x20 && !(a == 0x20 && c == 0x02) && !(a == 0x20 && c == 0x01 && (d == 0 && b[3] == 0 || d == 0x0D && (b[3] & 255) == 0xB8));
    }

    /** address written in a page: what URI refuses becomes %XX */
    static URI parse(String url) throws IOException {
        var out = new StringBuilder();
        for (byte x : url.strip().getBytes(StandardCharsets.UTF_8)) {
            char ch = (char) (x & 255);
            if (ch <= ' ' || ch >= 127 || "\"<>\\^`{|}".indexOf(ch) >= 0) out.append(String.format("%%%02X", x & 255));
            else out.append(ch);
        }
        try {
            var uri = new URI(out.toString().replaceFirst("#.*", ""));
            var scheme = String.valueOf(uri.getScheme()).toLowerCase(Locale.ROOT);
            if ((scheme.equals("http") || scheme.equals("https")) && uri.getHost() != null && uri.getUserInfo() == null) return uri;
        } catch (URISyntaxException e) {
            // falls through to the error below
        }
        throw new IOException(Msg.of("address_scheme_refused", "Address not accepted (only http and https)"));
    }

    /** Referer as browsers send it: the full page on the same origin, only the origin otherwise, never https to http */
    static String referer(String page, URI to) {
        try {
            var from = parse(page == null ? "" : page);
            if (from.getScheme().equalsIgnoreCase("https") && to.getScheme().equalsIgnoreCase("http")) return null;
            boolean same = from.getScheme().equalsIgnoreCase(to.getScheme()) && from.getRawAuthority().equalsIgnoreCase(to.getRawAuthority());
            return same ? from.toASCIIString() : from.getScheme() + "://" + from.getRawAuthority() + "/";
        } catch (IOException e) {
            return null;
        }
    }

    /** GET from byte "from"; returns the final response, already without redirects */
    Response get(String url, String page, long from) throws IOException {
        return get(url, page, from, -1);
    }

    /** the same, only up to byte "to" (inclusive); -1 asks for the end */
    Response get(String url, String page, long from, long to) throws IOException {
        var uri = parse(url);
        for (int i = 0; i <= REDIRECTS; i++) {
            var r = send(uri, referer(page, uri), from, to);
            var next = r.headers().get("location");
            if (r.status() < 300 || r.status() >= 400 || next == null) return r;
            r.close();
            try {
                uri = parse(uri.resolve(parseReference(next)).toString());
            } catch (IllegalArgumentException e) {
                throw new IOException(Msg.of("redirect_refused", "Redirect address not accepted"));
            }
        }
        throw new IOException(Msg.of("too_many_redirects", "The site redirected too many times"));
    }

    private static String parseReference(String s) {
        return s.strip().replace(" ", "%20");
    }

    private Response send(URI uri, String referer, long from, long to) throws IOException {
        boolean tls = uri.getScheme().equalsIgnoreCase("https");
        var host = uri.getHost().replaceAll("^\\[|]$", "");
        int port = uri.getPort() >= 0 ? uri.getPort() : tls ? 443 : 80;
        InetAddress[] found;
        try {
            found = resolver.resolve(host);
        } catch (UnknownHostException e) {
            throw new IOException(Msg.of("site_not_found", "Could not find the site {host}", "host", host));
        }
        for (var a : found) {
            if (!allowed.test(a)) throw new IOException(Msg.of("private_address_refused", "Private or reserved address refused: {host}", "host", host));
        }
        var socket = new Socket();
        boolean done = false;
        try {
            socket.connect(new InetSocketAddress(found[0], port), 10_000);
            socket.setSoTimeout(20_000);
            if (tls) {
                var ssl = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault()).createSocket(socket, host, port, true);
                var params = ssl.getSSLParameters();
                params.setEndpointIdentificationAlgorithm("HTTPS"); // the certificate must match the requested name
                ssl.setSSLParameters(params);
                socket = ssl;
                ssl.startHandshake();
            }
            var path = uri.getRawPath() == null || uri.getRawPath().isEmpty() ? "/" : uri.getRawPath();
            var request = new StringBuilder("GET ").append(path);
            if (uri.getRawQuery() != null) request.append('?').append(uri.getRawQuery());
            request.append(" HTTP/1.1\r\nHost: ").append(uri.getRawAuthority())
                    .append("\r\nUser-Agent: Mozilla/5.0 (compatible; CCTextBrowser/1.0)\r\nAccept: */*\r\nAccept-Encoding: identity\r\nConnection: close\r\n");
            if (from > 0 || to >= 0) request.append("Range: bytes=").append(from).append('-').append(to < 0 ? "" : to).append("\r\n");
            if (referer != null) request.append("Referer: ").append(referer).append("\r\n");
            socket.getOutputStream().write(request.append("\r\n").toString().getBytes(StandardCharsets.UTF_8));
            var in = new BufferedInputStream(socket.getInputStream(), 1 << 16);
            var status = line(in).split(" ", 3);
            if (status.length < 2 || !status[0].startsWith("HTTP/")) throw new IOException(Msg.of("site_not_http", "The site did not answer in HTTP"));
            Map<String, String> headers = new HashMap<>();
            int size = 0;
            for (String h; !(h = line(in)).isEmpty(); ) {
                size += h.length();
                if (size > HEADERS) throw new IOException(Msg.of("headers_too_big", "The headers are too big"));
                int colon = h.indexOf(':');
                if (colon > 0) headers.put(h.substring(0, colon).toLowerCase(Locale.ROOT), h.substring(colon + 1).strip());
            }
            int code = Integer.parseInt(status[1]);
            InputStream body = in;
            if (String.valueOf(headers.get("transfer-encoding")).contains("chunked")) body = new Chunked(in);
            else if (headers.containsKey("content-length")) body = new Sized(in, Long.parseLong(headers.get("content-length")));
            done = true;
            return new Response(code, headers, body, uri, socket);
        } catch (NumberFormatException e) {
            throw new IOException(Msg.of("site_bad_response", "The site's response makes no sense"));
        } finally {
            if (!done) socket.close();
        }
    }

    private static String line(InputStream in) throws IOException {
        var out = new StringBuilder();
        for (int c = in.read(); c != '\n'; c = in.read()) {
            if (c < 0) throw new EOFException(Msg.of("site_closed", "The site closed the connection"));
            if (out.length() > HEADERS) throw new IOException(Msg.of("headers_too_big", "The headers are too big"));
            if (c != '\r') out.append((char) c);
        }
        return out.toString();
    }

    /** body with an announced size: ending early is an error (connection dropped) */
    private static class Sized extends InputStream {
        private final InputStream in;
        long left;

        Sized(InputStream in, long length) {
            this.in = in;
            this.left = length;
        }

        @Override
        public int read() throws IOException {
            var one = new byte[1];
            return read(one, 0, 1) < 0 ? -1 : one[0] & 255;
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            if (left == 0) return -1;
            int n = in.read(b, off, (int) Math.min(len, left));
            if (n < 0) throw new EOFException(Msg.of("connection_dropped", "The connection dropped in the middle of the video"));
            left -= n;
            return n;
        }
    }

    private static final class Chunked extends Sized {
        private final InputStream in;
        private boolean end;

        Chunked(InputStream in) {
            super(in, 0);
            this.in = in;
        }

        @Override
        public int read(byte[] b, int off, int len) throws IOException {
            if (end) return -1;
            if (left == 0) {
                var size = line(in);
                if (size.isEmpty()) size = line(in); // the end of the previous chunk
                try {
                    left = Long.parseLong(size.split(";")[0].strip(), 16);
                } catch (NumberFormatException e) {
                    throw new IOException(Msg.of("site_bad_response", "The site's response makes no sense"));
                }
                if (left < 0) throw new IOException(Msg.of("site_bad_response", "The site's response makes no sense"));
                if (left == 0) {
                    end = true;
                    return -1;
                }
            }
            return super.read(b, off, len);
        }
    }
}
