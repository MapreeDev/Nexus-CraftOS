package dev.mapree.nexusrelay;

import java.io.Closeable;
import java.io.IOException;

/** Bytes que o FFmpeg le pelo Java: ele nunca abre rede nem arquivo por conta propria. */
interface Source extends Closeable {
    /** -1 no fim */
    int read(byte[] b, int len) throws IOException;

    default boolean seekable() {
        return false;
    }

    /** posicao absoluta; -1 quando nao da para pular */
    default long seek(long to) throws IOException {
        return -1;
    }

    default long size() {
        return -1;
    }
}
