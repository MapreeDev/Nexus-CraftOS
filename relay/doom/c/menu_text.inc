
// Nexus: o menu em texto, para a tela pequena do computador. O build.sh poe isto no fim do m_menu.c, de onde
// se ve o que e privado dele. Uma linha por item: '*' no escolhido, ' ' nos outros; o nome e o do grafico
// (o Java traduz) ou o do jogo salvo.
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
            if (item->status == -1) continue; // espaco em branco
            n += snprintf(out + n, size - n, "%c%s%s\n", i == itemOn ? '*' : ' ',
                          currentMenu == &LoadDef || currentMenu == &SaveDef ? savegamestrings[i] : item->name,
                          saveStringEnter && i == saveSlot ? "_" : "");
            if (n >= size) return size - 1;
        }
    }
    return n;
}
