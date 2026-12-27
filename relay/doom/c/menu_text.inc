
// Nexus: the menu as text, for the computer's small screen. build.sh appends this to the end of m_menu.c,
// so it can reach what is private there. One line per item: '*' on the chosen one, ' ' on the others; the name is the graphic's
// (Java translates it) or the saved game's.
int nexus_menu(char *out, int size)
{
    int i, n = 0;

    if (messageToPrint)
    {
        const char *c;
        out[n++] = ' ';
        for (c = messageString; *c != '\0' && n < size - 2; c++)
        {
            out[n++] = *c;
            if (*c == '\n') out[n++] = ' ';
        }
        out[n++] = '\n';
    }
    else if (menuactive)
    {
        for (i = 0; i < currentMenu->numitems; i++)
        {
            menuitem_t *item = &currentMenu->menuitems[i];
            if (item->status == -1) continue; // blank space
            n += snprintf(out + n, size - n, "%c%s%s\n", i == itemOn ? '*' : ' ',
                          currentMenu == &LoadDef || currentMenu == &SaveDef ? savegamestrings[i] : item->name,
                          saveStringEnter && i == saveSlot ? "_" : "");
            if (n >= size) return size - 1;
        }
    }
    return n;
}
