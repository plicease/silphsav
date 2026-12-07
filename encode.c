/*
 * encode.c - read the INI form of a save (docs/INI-FORMAT.md, "Reading")
 */

#include <string.h>
#include <libc16.h>

#include "save.h"

#define LINE_MAX_LEN   255

#define NUM_OK         0
#define NUM_MALFORMED  1
#define NUM_BIG        2      /* more than an unsigned long holds */

static int blank(char c)
{
    return c == ' ' || c == '\t';
}

/* Appends the decimal V to S. */
static void cat_num(char *s, unsigned long v)
{
    libc16_ultoa(v, s + strlen(s), 10);
}

/* Appends N bytes of S to MSG, quoted, at most 40 of them. */
static void cat_quoted(char *msg, const char *s, unsigned n)
{
    char *e;

    strcat(msg, "'");
    e = msg + strlen(msg);
    if (n > 40) {
        memcpy(e, s, 37);
        strcpy(e + 37, "...");
    } else {
        memcpy(e, s, n);
        e[n] = '\0';
    }
    strcat(msg, "'");
}

/*
 * Parses N bytes at S as a decimal number, or as hex after 0x or 0X,
 * into *V. Returns NUM_OK, NUM_MALFORMED, or NUM_BIG for a well-formed
 * number too large for an unsigned long (*V is then not set). Once too
 * large, a number stays so, whatever digits follow.
 */
static int parse_num(const char *s, unsigned n, unsigned long *v)
{
    unsigned base = 10;
    int big = 0;

    if (n > 2 && s[0] == '0' && (s[1] == 'x' || s[1] == 'X')) {
        base = 16;
        s += 2;
        n -= 2;
    }
    if (n == 0)
        return NUM_MALFORMED;
    *v = 0;
    for (; n; n--, s++) {
        unsigned d;

        if (*s >= '0' && *s <= '9')
            d = *s - '0';
        else if (base == 16 && *s >= 'a' && *s <= 'f')
            d = *s - 'a' + 10;
        else if (base == 16 && *s >= 'A' && *s <= 'F')
            d = *s - 'A' + 10;
        else
            return NUM_MALFORMED;
        if (*v > (0xFFFFFFFFUL - d) / base)
            big = 1;
        else
            *v = *v * base + d;
    }
    return big ? NUM_BIG : NUM_OK;
}

/* The field whose key is the N bytes at S, case ignored, or -1. */
static int find_field(const char *s, unsigned n)
{
    unsigned i;

    for (i = 0; i < save_nfields; i++) {
        const char *k = save_fields[i].key;
        unsigned j;

        if (strlen(k) != n)
            continue;
        for (j = 0; j < n; j++) {
            char a = s[j], b = k[j];

            if (a >= 'A' && a <= 'Z')
                a += 'a' - 'A';
            if (a != b)
                break;
        }
        if (j == n)
            return (int)i;
    }
    return -1;
}

/* The largest value of field F. */
static unsigned long field_max(const struct field *f)
{
    switch (f->kind) {
    case K_FORMAT: return 0xFFFFFFFFUL;   /* any number; checked later */
    case K_SCORE:  return 999999UL;
    case K_STAGE:  return 255;
    default:       return f->max;
    }
}

/*
 * Parses one line, without its line end: N bytes at S. Returns NULL or a
 * message in MSG. *FORMAT_BIG is set for a format version too large for
 * an unsigned long.
 */
static const char *parse_line(const char *s, unsigned n, int *section,
                              unsigned *seen, unsigned long *val,
                              int *format_big, unsigned lineno, char *msg)
{
    const char *key, *v;
    unsigned klen, vlen, i;
    unsigned long num;
    int f, r;

    if (n > LINE_MAX_LEN) {
        strcpy(msg, "line longer than 255 characters");
        return msg;
    }
    for (i = 0; i < n; i++) {
        unsigned char c = (unsigned char)s[i];

        if (c == '\t' || (c >= 0x20 && c < 0x7f))
            continue;
        strcpy(msg, c == '\r' ? "carriage return inside a line"
                              : "not an ASCII text character (code ");
        if (c != '\r') {
            cat_num(msg, c);
            strcat(msg, ")");
        }
        return msg;
    }

    while (n && blank(*s))
        s++, n--;
    while (n && blank(s[n - 1]))
        n--;
    if (n == 0 || *s == ';' || *s == '#')
        return 0;

    if (*s == '[') {
        if (s[n - 1] != ']') {
            strcpy(msg, "section line without ']'");
            return msg;
        }
        s++;
        n -= 2;
        while (n && blank(*s))
            s++, n--;
        while (n && blank(s[n - 1]))
            n--;
        if (n != 4 || (strnicmp(s, "save", 4) != 0)) {
            strcpy(msg, "unknown section ");
            cat_quoted(msg, s, n);
            strcat(msg, "; only [save] is allowed");
            return msg;
        }
        if (*section) {
            strcpy(msg, "second [save] section");
            return msg;
        }
        *section = 1;
        return 0;
    }

    v = memchr(s, '=', n);
    if (!v) {
        strcpy(msg, "expected KEY = VALUE, a comment or [save]");
        return msg;
    }
    if (!*section) {
        strcpy(msg, "key before the [save] section");
        return msg;
    }
    key = s;
    klen = (unsigned)(v - s);
    while (klen && blank(key[klen - 1]))
        klen--;
    if (klen == 0) {
        strcpy(msg, "expected KEY = VALUE; the key is missing");
        return msg;
    }
    f = find_field(key, klen);
    if (f < 0) {
        strcpy(msg, "unknown key ");
        cat_quoted(msg, key, klen);
        return msg;
    }
    if (seen[f]) {
        strcpy(msg, "duplicate key '");
        strcat(msg, save_fields[f].key);
        strcat(msg, "' (first on line ");
        cat_num(msg, seen[f]);
        strcat(msg, ")");
        return msg;
    }
    seen[f] = lineno;

    /*
     * The value: one word, then optionally a comment, which may follow
     * the word directly (a value has no ';' or '#' of its own).
     */
    v++;
    vlen = n - (unsigned)(v - s);
    while (vlen && blank(*v))
        v++, vlen--;
    for (i = 0; i < vlen && !blank(v[i]) && v[i] != ';' && v[i] != '#'; i++)
        ;
    {
        unsigned j = i;

        while (j < vlen && blank(v[j]))
            j++;
        if (j < vlen && v[j] != ';' && v[j] != '#')
            i = vlen;       /* more than one word: reported as malformed */
    }
    vlen = i;

    r = parse_num(v, vlen, &num);
    if (r == NUM_MALFORMED) {
        strcpy(msg, "malformed value ");
        cat_quoted(msg, v, vlen);
        strcat(msg, " for '");
        strcat(msg, save_fields[f].key);
        strcat(msg, "'; expected a decimal number or 0x and hex digits");
        return msg;
    }
    if (r == NUM_BIG && save_fields[f].kind == K_FORMAT) {
        *format_big = 1;        /* reported as unsupported, later */
        return 0;
    }
    if (r == NUM_BIG || num > field_max(&save_fields[f])) {
        strcpy(msg, "value ");
        cat_quoted(msg, v, vlen);
        strcat(msg, " for '");
        strcat(msg, save_fields[f].key);
        strcat(msg, "' is out of range 0-");
        cat_num(msg, field_max(&save_fields[f]));
        return msg;
    }
    val[f] = num;
    return 0;
}

const char *encode_ini(const char *text, unsigned len, unsigned char *p,
                       unsigned *line, char *msg)
{
    unsigned seen[32];
    unsigned long val[32];
    int section = 0, format_big = 0;
    unsigned lineno = 0, pos = 0, i;
    int format_field = -1;
    const char *first = 0;
    unsigned first_line = 0;
    char first_msg[MSG_SIZE];

    memset(seen, 0, sizeof seen);
    memset(val, 0, sizeof val);
    for (i = 0; i < save_nfields; i++)
        if (save_fields[i].kind == K_FORMAT)
            format_field = (int)i;

    /*
     * Every line is parsed and the first error kept, so that an
     * unsupported format version is reported in place of the errors it
     * explains (unknown keys from a later version, say).
     */
    while (pos < len) {
        const char *s = text + pos;
        const char *nl = memchr(s, '\n', len - pos);
        unsigned n = nl ? (unsigned)(nl - s) : len - pos;
        const char *bad;

        pos += n + (nl ? 1 : 0);
        lineno++;
        if (n && s[n - 1] == '\r')
            n--;
        bad = parse_line(s, n, &section, seen, val, &format_big, lineno,
                         msg);
        if (bad && !first) {
            strcpy(first_msg, bad);
            first = first_msg;
            first_line = lineno;
        }
    }

    if (format_field >= 0 && seen[format_field] &&
        (format_big || val[format_field] != INI_FORMAT)) {
        strcpy(msg, "unsupported INI format version ");
        if (format_big)
            strcat(msg, "larger than 4294967295");
        else
            cat_num(msg, val[format_field]);
        strcat(msg, "; silphsav reads format 1");
        *line = seen[format_field];
        return msg;
    }
    if (first) {
        strcpy(msg, first);
        *line = first_line;
        return msg;
    }
    if (!section) {
        strcpy(msg, "no [save] section");
        *line = 0;
        return msg;
    }
    for (i = 0; i < save_nfields; i++) {
        if (!seen[i]) {
            strcpy(msg, "missing key '");
            strcat(msg, save_fields[i].key);
            strcat(msg, "'");
            *line = 0;
            return msg;
        }
    }

    memset(p, 0, SAVE_SIZE);
    for (i = 0; i < save_nfields; i++) {
        const struct field *f = &save_fields[i];
        unsigned long v = val[i];
        unsigned d;

        switch (f->kind) {
        case K_STAGE:
            p[B_STAGE] = p[B_CHECK1] = p[B_CHECK2] = (unsigned char)v;
            break;
        case K_SCORE:
            for (d = 0; d < SCORE_DIGITS; d++) {
                p[B_SCORE + d] = (unsigned char)(v % 10);
                v /= 10;
            }
            break;
        case K_BYTE:
            p[f->byte] = (unsigned char)v;
            break;
        }
    }
    return 0;
}
