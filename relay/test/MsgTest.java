package dev.mapree.nexusrelay;

public final class MsgTest {
    public static void main(String[] a) {
        same(Msg.of("busy", "Too many requests"), "[busy] Too many requests");
        same(Msg.of("no_site", "No site {host}", "host", "a b]%"), "[no_site host=a%20b%5D%25] No site a b]%");
        System.out.println("messages OK");
    }

    static void same(String got, String want) {
        if (!got.equals(want)) throw new AssertionError(got);
    }
}
