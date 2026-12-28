package dev.mapree.nexusrelay;

import java.io.IOException;

/** A video the relay knows how to play. */
interface Clip {
    String title();

    /** seconds; 0 when the file does not say */
    int duration();

    /** live stream: no duration and no seeking */
    default boolean live() {
        return false;
    }

    /** the picture, from "start"; with the sound too when audio() is null. Null: only sound, with cover() on the screen */
    Media video(int[][] sizes, double start) throws IOException;

    /** image file shown when there is no picture; null when there is none */
    default byte[] cover() throws IOException {
        return null;
    }

    /** the sound, when it comes apart from the picture */
    default Media audio(double start) throws IOException {
        return null;
    }
}
