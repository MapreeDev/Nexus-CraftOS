package dev.mapree.nexusrelay;

import javax.net.ssl.SSLSocket;
import javax.net.ssl.SSLSocketFactory;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import java.util.function.Predicate;

/**
 * Unico caminho de rede para enderecos vindos do jogador. So http e https; o nome e resolvido aqui,
 * todos os enderecos sao conferidos e a conexao vai para o IP conferido (o DNS nao tem segunda chance).
 * Cada redirecionamento passa pela mesma conferencia.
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

    /** so para os testes, que precisam de um servidor local: nada de fora do pacote muda a regra */
    Net(Resolver resolver, Predicate<InetAddress> allowed) {
        this.resolver = resolver;
        this.allowed = allowed;
    }

    /** endereco de internet: fora loopback, redes privadas, link-local, metadados de nuvem e reservados */
    static boolean isPublic(InetAddress address) {
        byte[] b = address.getAddress();
        int a = b[0] & 255, c = b[1] & 255, d = b[2] & 255;
        if (address instanceof Inet4Address) {
            return !(a == 0 || a == 10 || a == 127 || a >= 224
                    || a == 100 && c >= 64 && c < 128 // CGNAT (e os metadados da Alibaba)
                    || a == 169 && c == 254 // link-local e metadados
                    || a == 172 && c >= 16 && c < 32
                    || a == 192 && (c == 168 || c == 0 && (d == 0 || d == 2) || c == 88 && d == 99)
                    || a == 198 && (c == 18 || c == 19 || c == 51 && d == 100)
                    || a == 203 && c == 0 && d == 113
                    || a == 168 && c == 63 && d == 129 && (b[3] & 255) == 16); // metadados do Azure
        }
        // IPv6: so o unicast global, menos os tuneis que carregam um IPv4 e a documentacao
        return (a & 0xE0) == 0x20 && !(a == 0x20 && c == 0x02) && !(a == 0x20 && c == 0x01 && (d == 0 && b[3] == 0 || d == 0x0D && (b[3] & 255) == 0xB8));
    }

    /** endereco escrito numa pagina: o que o URI recusa vira %XX */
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
            // cai no erro abaixo
        }
        throw new IOException("Endere\u00e7o n\u00e3o aceito (s\u00f3 http e https)");
    }

    /** Referer como o padrao dos navegadores: pagina inteira na mesma origem, so a origem fora dela, nada de https para http */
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

    /** GET a partir do byte "from"; devolve a resposta final, ja sem redirecionamentos */
    Response get(String url, String page, long from) throws IOException {
        return get(url, page, from, -1);
    }

    /** o mesmo, so ate o byte "to" (inclusive); -1 pede ate o fim */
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
                throw new IOException("Endere\u00e7o n\u00e3o aceito no redirecionamento");
            }
        }
        throw new IOException("O site fez redirecionamentos demais");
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
            throw new IOException("N\u00e3o achei o site " + host);
        }
        for (var a : found) {
            if (!allowed.test(a)) throw new IOException("Endere\u00e7o privado ou reservado recusado: " + host);
        }
        var socket = new Socket();
        boolean done = false;
        try {
            socket.connect(new InetSocketAddress(found[0], port), 10_000);
            socket.setSoTimeout(20_000);
            if (tls) {
                var ssl = (SSLSocket) ((SSLSocketFactory) SSLSocketFactory.getDefault()).createSocket(socket, host, port, true);
                var params = ssl.getSSLParameters();
                params.setEndpointIdentificationAlgorithm("HTTPS"); // o certificado tem de ser do nome pedido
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
            if (status.length < 2 || !status[0].startsWith("HTTP/")) throw new IOException("O site n\u00e3o respondeu em HTTP");
            Map<String, String> headers = new HashMap<>();
            int size = 0;
            for (String h; !(h = line(in)).isEmpty(); ) {
                size += h.length();
                if (size > HEADERS) throw new IOException("Cabe\u00e7alhos grandes demais");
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
            throw new IOException("Resposta do site sem sentido");
        } finally {
            if (!done) socket.close();
        }
    }

    private static String line(InputStream in) throws IOException {
        var out = new StringBuilder();
        for (int c = in.read(); c != '\n'; c = in.read()) {
            if (c < 0) throw new EOFException("O site fechou a conex\u00e3o");
            if (out.length() > HEADERS) throw new IOException("Cabe\u00e7alhos grandes demais");
            if (c != '\r') out.append((char) c);
        }
        return out.toString();
    }

    /** corpo com tamanho anunciado: acabar antes e erro (conexao caiu) */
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
            if (n < 0) throw new EOFException("A conex\u00e3o caiu no meio do v\u00eddeo");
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
                if (size.isEmpty()) size = line(in); // o fim do pedaco anterior
                try {
                    left = Long.parseLong(size.split(";")[0].strip(), 16);
                } catch (NumberFormatException e) {
                    throw new IOException("Resposta do site sem sentido");
                }
                if (left < 0) throw new IOException("Resposta do site sem sentido");
                if (left == 0) {
                    end = true;
                    return -1;
                }
            }
            return super.read(b, off, len);
        }
    }
}
