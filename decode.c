/*
 * decode.c - write a decoded save as INI (docs/INI-FORMAT.md)
 */

#include <string.h>
#include <libc16.h>

#include "save.h"

static void text_byte(struct text *t, char c)
{
    if (t->len < t->size)
        t->buf[t->len++] = c;
    else
        t->full = 1;
}

void text_put(struct text *t, const char *s)
{
    for (; *s; s++) {
        if (*s == '\n')
            text_byte(t, '\r');
        text_byte(t, *s);
    }
}

void text_num(struct text *t, unsigned long v)
{
    char buf[12];

    text_put(t, libc16_ultoa(v, buf, 10));
}

void text_hex(struct text *t, unsigned v)
{
    static const char digits[] = "0123456789ABCDEF";

    text_put(t, "0x");
    text_byte(t, digits[(v >> 4) & 0xf]);
    text_byte(t, digits[v & 0xf]);
}

/* Writes COMMENT's lines, each as "; LINE". */
static void put_comment(struct text *t, const char *comment)
{
    const char *s = comment;

    while (*s) {
        const char *nl = strchr(s, '\n');
        unsigned n = nl ? (unsigned)(nl - s) : strlen(s);

        text_put(t, "; ");
        while (n--)
            text_byte(t, *s++);
        text_put(t, "\n");
        if (*s == '\n')
            s++;
    }
}

void decode_ini(const unsigned char *p, struct text *t)
{
    unsigned i;

    text_put(t,
        "; Silpheed (DOS v2.2) save file, decoded by silphsav.\n"
        "; Edit the values, then encode with: silphsav -e FILE.INI FILE.SAV\n"
        "; Byte numbers are offsets in the 26-byte decoded record; see\n"
        "; docs/INI-FORMAT.md and docs/SILPHEED-SAVE-FORMAT.md. Meanings\n"
        "; marked [inferred] or [unknown] are not confirmed: keep the values\n"
        "; of real saves unless experimenting. Every key is required.\n"
        "\n"
        "[save]\n");

    for (i = 0; i < save_nfields; i++) {
        const struct field *f = &save_fields[i];

        text_put(t, "\n");
        put_comment(t, f->comment);
        if (f->kind == K_STAGE) {
            unsigned s = p[B_STAGE];

            text_put(t, "; This value loads as in-memory ");
            text_num(t, save_loaded_stage(s));
            text_put(t, ".\n");
            if (s < STAGE_MIN || s > STAGE_MAX)
                text_put(t, "; It is outside the documented range 1-21.\n");
        }
        text_put(t, f->key);
        text_put(t, " = ");
        switch (f->kind) {
        case K_FORMAT:
            text_num(t, INI_FORMAT);
            break;
        case K_SCORE:
            text_num(t, save_score(p));
            break;
        default:
            if (f->hex)
                text_hex(t, p[f->byte]);
            else
                text_num(t, p[f->byte]);
            break;
        }
        text_put(t, "\n");
    }
}
