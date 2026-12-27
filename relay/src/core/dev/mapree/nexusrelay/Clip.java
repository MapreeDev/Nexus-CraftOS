package dev.mapree.nexusrelay;

import java.io.IOException;

/** Um video que o relay sabe tocar. */
interface Clip {
    String title();

    /** segundos; 0 quando o arquivo nao diz */
    int duration();

    /** transmissao ao vivo: sem duracao nem avanco */
    default boolean live() {
        return false;
    }

    /** a imagem, a partir de "start"; com o som junto quando audio() e null */
    Media video(int[][] sizes, double start) throws IOException;

    /** o som, quando vem separado da imagem */
    default Media audio(double start) throws IOException {
        return null;
    }
}
