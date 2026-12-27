package dev.mapree.nexusrelay;

import java.nio.charset.StandardCharsets;

public record Reply(int status, byte[] body, String type) {
    public static Reply text(int status, String s) {
        return new Reply(status, s.getBytes(StandardCharsets.UTF_8), "text/plain; charset=utf-8");
    }
}
