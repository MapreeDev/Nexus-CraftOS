package dev.mapree.nexusrelay;

import java.io.Closeable;
import java.io.IOException;

/** Bytes that FFmpeg reads through Java: it never opens the network or a file on its own. */
interface Source extends Closeable {
    /** -1 at the end */
    int read(byte[] b, int len) throws IOException;

    default boolean seekable() {
        return false;
    }

    /** absolute position; -1 when seeking is not possible */
    default long seek(long to) throws IOException {
        return -1;
    }

    default long size() {
        return -1;
    }
}
