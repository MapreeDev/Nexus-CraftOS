package dev.mapree.nexusrelay;

/** O jogo que roda dentro do processo do Doom: o de verdade (relay/doom) ou o falso dos testes. */
interface DoomGame {
    /** o que o jogo pede ao host; chamado na thread do jogo */
    interface Io {
        /** tela de 320x200 indices e a paleta de 256 cores em BGRA */
        void frame(byte[] screen, byte[] palette);

        /** -1: nenhuma tecla; senao pressionada << 8 | codigo do Doom */
        int key();

        /** lump DMX (efeito do WAD), volume de 0 a 127 */
        void soundStart(int channel, byte[] lump, int volume, int separation);

        void soundStop(int channel);

        boolean soundPlaying(int channel);

        void soundParams(int channel, int volume, int separation);
    }

    /** volta quando o jogador sai pelo menu */
    void run(Io io) throws Exception;
}
