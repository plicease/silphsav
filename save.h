/*
 * save.h - the Silpheed (DOS v2.2) save record
 *
 * docs/SILPHEED-SAVE-FORMAT.md is the authority for everything here;
 * docs/INI-FORMAT.md describes the editable text form.
 */

#ifndef SAVE_H
#define SAVE_H

#define SAVE_SIZE    26     /* bytes in a save file, encoded or decoded */

#define B_STAGE       0     /* stored stage (format spec section 4) */
#define B_CHECK1      4     /* check bytes: always equal to byte 0 */
#define B_CHECK2     20
#define B_SCORE      11     /* score digits, ones digit first ... */
#define SCORE_DIGITS  6     /* ... to byte 16 */
#define B_SHIELD     18
#define SHIELD_MAX    6

#define STAGE_MIN     1     /* documented range of the stored stage */
#define STAGE_MAX    21

#define INI_FORMAT    1     /* the INI format version written and read */

/* Kinds of INI key */
#define K_FORMAT      0     /* format = 1 */
#define K_STAGE       1     /* byte 0, copied to bytes 4 and 20 */
#define K_SCORE       2     /* bytes 11-16 as one decimal number */
#define K_BYTE        3     /* one byte */

/* One key of the [save] section, in the order decode writes them. */
struct field {
    const char *key;
    unsigned char kind;     /* K_* */
    unsigned char byte;     /* K_BYTE: its offset */
    unsigned char hex;      /* written as 0xNN rather than decimal */
    unsigned char max;      /* largest value accepted (K_BYTE) */
    const char *comment;    /* lines, each ending in \n, without "; " */
};

extern const struct field save_fields[];
extern const unsigned save_nfields;

void save_decrypt(const unsigned char *in, unsigned char *out);
void save_encrypt(const unsigned char *in, unsigned char *out);

/* The stage value the game keeps in memory after loading STORED. */
unsigned save_loaded_stage(unsigned stored);

/* The score held in decoded bytes 11-16 (whose digits must be 0-9). */
unsigned long save_score(const unsigned char *p);

/*
 * The size of a buffer for the messages that save_check and encode_ini
 * build. The longest save_check builds, for check bytes of three digits
 * each, is 95 characters, and the longest encode_ini builds, a
 * malformed value quoted at its 40-character limit for equip_value_1,
 * is 126; tests/run.sh checks both.
 */
#define MSG_SIZE     160

/*
 * Checks a decoded record. Returns NULL if it is a valid save, or else
 * a message, written into MSG, of MSG_SIZE bytes.
 */
const char *save_check(const unsigned char *p, char *msg);

/* Text built in a fixed buffer; FULL is set if it did not fit. */
struct text {
    char *buf;
    unsigned len, size;
    int full;
};

void text_put(struct text *t, const char *s);   /* \n is written as CR LF */
void text_num(struct text *t, unsigned long v);
void text_hex(struct text *t, unsigned v);      /* 0xNN */

/* Writes the INI form (docs/INI-FORMAT.md) of the decoded save P to T. */
void decode_ini(const unsigned char *p, struct text *t);

/*
 * Parses the INI TEXT, LEN bytes (docs/INI-FORMAT.md, "Reading"), into
 * the decoded save P, with bytes 4 and 20 set from stored_stage.
 * Returns NULL, or else a message written into MSG, of MSG_SIZE bytes,
 * and in *LINE the line it is about (0 for the whole text).
 */
const char *encode_ini(const char *text, unsigned len, unsigned char *p,
                       unsigned *line, char *msg);

#endif
