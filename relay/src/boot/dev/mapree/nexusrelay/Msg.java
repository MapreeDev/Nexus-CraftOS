package dev.mapree.nexusrelay;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;

/** A message for the player: "[code name=value] English text". Nexus translates it by the code (relay.code in lang/). */
public final class Msg {
    private Msg() {}

    /** args: name, value, name, value...; {name} in the text takes the value. */
    public static String of(String code, String english, Object... args) {
        var head = new StringBuilder("[").append(code);
        for (int i = 0; i < args.length; i += 2) {
            String value = String.valueOf(args[i + 1]);
            english = english.replace("{" + args[i] + "}", text(value));
            head.append(' ').append(args[i]).append('=')
                .append(URLEncoder.encode(value, StandardCharsets.ISO_8859_1).replace("+", "%20"));
        }
        return head.append("] ").append(english).toString();
    }

    /** The English of a message without its head, as it reads inside another */
    private static String text(String message) {
        return message.replaceFirst("^\\[\\w+[^\\]]*] ", "");
    }
}
