package dev.mapree.nexusrelay;

import java.nio.file.Path;

/** O jogo que roda dentro do processo do Doom: o de verdade (relay/doom) ou o falso dos testes. */
interface DoomGame {
    /** o que o jogo pede ao host; chamado na thread do jogo */
    interface Io {
        /** tela de 320x200 indices e a paleta de 256 cores em BGRA */
        void frame(byte[] screen, byte[] palette);

        /** a cada quadro, antes dele: "vida armadura municao" (vazio fora do jogo) e uma linha por item do menu */
        void status(byte[] text);

        /** -1: nenhuma tecla; senao pressionada << 8 | codigo do Doom */
        int key();

        /** lump DMX (efeito do WAD), volume de 0 a 127 */
        void soundStart(int channel, byte[] lump, int volume, int separation);

        void soundStop(int channel);

        boolean soundPlaying(int channel);

        void soundParams(int channel, int volume, int separation);

        /** o lump GENMIDI do WAD (os instrumentos) e cada musica (MIDI ou MUS), na thread do jogo */
        void musicBank(byte[] lump);

        void musicSong(byte[] lump);

        void musicPlay(boolean loop);

        void musicStop();

        void musicPause(boolean on);

        /** 0 a 127, o do menu do jogo */
        void musicVolume(int volume);

        /** o jogo acabou de gravar um jogo salvo, por inteiro */
        void saved();
    }

    /** volta quando o jogador sai pelo menu; home: a pasta onde o jogo grava */
    void run(Io io, Path home) throws Exception;
}
