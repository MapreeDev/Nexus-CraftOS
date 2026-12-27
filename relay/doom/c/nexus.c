// SPDX-License-Identifier: GPL-3.0-or-later
// A plataforma do Nexus para o doomgeneric: tela, teclas, relogio e som sao funcoes do Java.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#include "doomgeneric.h"
#include "m_argv.h"
#include "i_sound.h"
#include "i_video.h"
#include "w_wad.h"
#include "z_zone.h"
#include "deh_str.h"
#include "doomstat.h"
#include "d_items.h"
#include "m_config.h"
#include "m_misc.h"

#define HOST(name) __attribute__((import_module("nexus"), import_name(#name)))
HOST(frame) void host_frame(const pixel_t *screen, const void *colors);
HOST(ticks) uint32_t host_ticks(void);
HOST(sleep) void host_sleep(uint32_t ms);
HOST(key) int host_key(void); // -1: nenhuma; senao pressionada << 8 | codigo
HOST(saved) void host_saved(void); // um jogo salvo acabou de ser gravado
HOST(music_data) void host_music_data(int song, const void *lump, int size); // 0: GENMIDI; 1: uma musica
HOST(music) void host_music(int op, int arg); // 0 parar, 1 tocar (repetindo), 2 pausar, 3 volume
HOST(status) void host_status(const char *text, int size); // placar e menu, para a tela pequena
int nexus_menu(char *out, int size); // menu_text.inc
HOST(sound_start) void host_sound_start(int channel, const void *lump, int size, int vol, int sep);
HOST(sound_stop) void host_sound_stop(int channel);
HOST(sound_playing) int host_sound_playing(int channel);
HOST(sound_params) void host_sound_params(int channel, int vol, int sep);

pixel_t *DG_ScreenBuffer;
boolean net_client_connected = false; // sem rede: o dummy.c do doomgeneric nao traz aviso de licenca
boolean drone = false;

void M_FindResponseFile(void);
void D_DoomMain(void);
void doomgeneric_Tick(void);

void DG_Init(void) {}
void DG_SetWindowTitle(const char *title) { (void)title; }
void DG_DrawFrame(void)
{
    char text[600];
    int n = 0;
    player_t *p = &players[consoleplayer];

    if (gamestate == GS_LEVEL) // vida, armadura e municao da arma na mao (-1: nao gasta)
    {
        ammotype_t ammo = weaponinfo[p->readyweapon].ammo;
        n = snprintf(text, sizeof(text), "%d %d %d", p->health, p->armorpoints, ammo == am_noammo ? -1 : p->ammo[ammo]);
    }
    text[n++] = '\n';
    n += nexus_menu(text + n, sizeof(text) - n);
    host_status(text, n);
    host_frame(DG_ScreenBuffer, colors);
}
uint32_t DG_GetTicksMs(void) { return host_ticks(); }
void DG_SleepMs(uint32_t ms) { host_sleep(ms); }

int DG_GetKey(int *pressed, unsigned char *key)
{
    int k = host_key();
    if (k < 0) return 0;
    *pressed = k >> 8;
    *key = k & 255;
    return 1;
}

int main(int argc, char **argv)
{
    myargc = argc;
    myargv = argv;
    M_FindResponseFile();
    DG_ScreenBuffer = malloc(DOOMGENERIC_RESX * DOOMGENERIC_RESY);
    D_DoomMain();
    for (;;) doomgeneric_Tick();
}

// ---- som: o Java le os lumps, toca a musica e mistura com os efeitos ----

int snd_musicdevice = SNDDEVICE_SB;
int snd_sfxdevice = SNDDEVICE_SB;
int snd_samplerate = 48000;
int snd_cachesize = 64 * 1024 * 1024;
int snd_maxslicetime_ms = 28;
char *snd_musiccmd = "";

void I_InitTimidityConfig(void) {}
// chamado depois da configuracao: um mapa grande passa do teto do Doom original e derrubaria o jogo ao salvar
extern int vanilla_savegame_limit;
void I_InitSound(boolean use_sfx_prefix) { (void)use_sfx_prefix; vanilla_savegame_limit = 0; }
void I_ShutdownSound(void) {}
void I_UpdateSound(void) {}
void I_PrecacheSounds(sfxinfo_t *sounds, int num) { (void)sounds; (void)num; }
void I_BindSoundVariables(void) {}

int I_GetSfxLumpNum(sfxinfo_t *sfx)
{
    char name[9];
    if (sfx->link != NULL) sfx = sfx->link;
    M_snprintf(name, sizeof(name), "ds%s", DEH_String(sfx->name));
    return W_CheckNumForName(name); // um WAD sem o efeito so fica mudo
}

int I_StartSound(sfxinfo_t *sfx, int channel, int vol, int sep)
{
    if (sfx->lumpnum < 0) return channel;
    host_sound_start(channel, W_CacheLumpNum(sfx->lumpnum, PU_STATIC), W_LumpLength(sfx->lumpnum), vol, sep);
    W_ReleaseLumpNum(sfx->lumpnum); // o Java ja copiou
    return channel;
}

void I_StopSound(int channel) { host_sound_stop(channel); }
boolean I_SoundIsPlaying(int channel) { return host_sound_playing(channel); }
void I_UpdateSoundParams(int channel, int vol, int sep) { host_sound_params(channel, vol, sep); }

void I_InitMusic(void)
{
    int lump = W_CheckNumForName("genmidi"); // sem os instrumentos no WAD, sem musica
    if (lump < 0) return;
    host_music_data(0, W_CacheLumpNum(lump, PU_STATIC), W_LumpLength(lump));
    W_ReleaseLumpNum(lump);
}
void I_ShutdownMusic(void) {}
void I_SetMusicVolume(int volume) { host_music(3, volume); }
void I_PauseSong(void) { host_music(2, 1); }
void I_ResumeSong(void) { host_music(2, 0); }
void *I_RegisterSong(void *data, int len)
{
    host_music_data(1, data, len);
    return data;
}
void I_UnRegisterSong(void *handle) { (void)handle; }
void I_PlaySong(void *handle, boolean looping) { (void)handle; host_music(1, looping); }
void I_StopSong(void) { host_music(0, 0); }
boolean I_MusicIsPlaying(void) { return false; }

// o Doom so renomeia o jogo salvo pronto (temp.dsg -> doomsavN.dsg), e o rename do WASI no Chicory
// devolve "Not supported": copia, apaga e avisa o host, que guarda o arquivo inteiro
int __wrap_rename(const char *from, const char *to)
{
    char part[4096];
    size_t n;
    FILE *in = fopen(from, "rb"), *out = in != NULL ? fopen(to, "wb") : NULL;

    if (out == NULL)
    {
        if (in != NULL) fclose(in);
        return -1;
    }
    while ((n = fread(part, 1, sizeof(part), in)) > 0) fwrite(part, 1, n, out);
    fclose(in);
    if (fclose(out) != 0) return -1;
    remove(from);
    host_saved();
    return 0;
}

// o I_Error do Doom tenta abrir uma caixa de dialogo pelo shell
int system(const char *command) { (void)command; return -1; }
