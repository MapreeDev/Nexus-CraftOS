// SPDX-License-Identifier: GPL-3.0-or-later
// The interface the Doom code calls; the original doomgeneric has no "any later version" notice.
#ifndef NEXUS_DOOMGENERIC_H
#define NEXUS_DOOMGENERIC_H

#include <stdint.h>
#include <stdlib.h>

typedef uint8_t pixel_t; // CMAP256: each dot is an index into the palette
extern pixel_t *DG_ScreenBuffer;

void DG_Init(void);
void DG_DrawFrame(void);
void DG_SleepMs(uint32_t ms);
uint32_t DG_GetTicksMs(void);
int DG_GetKey(int *pressed, unsigned char *key);
void DG_SetWindowTitle(const char *title);

#endif
