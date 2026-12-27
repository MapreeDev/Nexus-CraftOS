package dev.mapree.nexusrelay;

import java.nio.file.Path;

/** The game that runs inside the Doom process: the real one (relay/doom) or the fake one used by the tests. */
interface DoomGame {
    /** what the game asks of the host; called on the game's thread */
    interface Io {
        /** 320x200 screen of indices and the 256-color palette in BGRA */
        void frame(byte[] screen, byte[] palette);

        /** on every frame, before it: "health armor ammo" (empty outside the game) and one line per menu item */
        void status(byte[] text);

        /** -1: no key; otherwise pressed << 8 | Doom key code */
        int key();

        /** DMX lump (a sound effect from the WAD), volume 0 to 127 */
        void soundStart(int channel, byte[] lump, int volume, int separation);

        void soundStop(int channel);

        boolean soundPlaying(int channel);

        void soundParams(int channel, int volume, int separation);

        /** the GENMIDI lump from the WAD (the instruments) and each song (MIDI or MUS), on the game's thread */
        void musicBank(byte[] lump);

        void musicSong(byte[] lump);

        void musicPlay(boolean loop);

        void musicStop();

        void musicPause(boolean on);

        /** 0 to 127, the game menu's volume */
        void musicVolume(int volume);

        /** the game has just written a saved game, whole */
        void saved();
    }

    /** returns when the player quits from the menu; home: the folder where the game writes */
    void run(Io io, Path home) throws Exception;
}
