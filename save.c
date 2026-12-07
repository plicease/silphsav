/*
 * save.c - the Silpheed (DOS v2.2) save record: cipher, field map and
 * validity
 *
 * docs/SILPHEED-SAVE-FORMAT.md is the authority for everything here.
 */

#include <string.h>
#include <libc16.h>

#include "save.h"

/* Section 2: K1, the first 26 bytes of "marriedonapril221978whatadayfor..." */
static const unsigned char k1[SAVE_SIZE] = {
    0x6d, 0x61, 0x72, 0x72, 0x69, 0x65, 0x64, 0x6f, 0x6e, 0x61, 0x70, 0x72, 0x69,
    0x6c, 0x32, 0x32, 0x31, 0x39, 0x37, 0x38, 0x77, 0x68, 0x61, 0x74, 0x61, 0x64
};

/* Section 2: K2, which follows the string's terminator in S.EXE */
static const unsigned char k2[SAVE_SIZE] = {
    0x10, 0x00, 0x05, 0x01, 0x30, 0x20, 0x13, 0x10, 0x05, 0x45, 0x50, 0x53, 0x17,
    0x33, 0x67, 0x73, 0x92, 0x90, 0x69, 0x63, 0x10, 0x15, 0x33, 0x42, 0x57, 0x62
};

void save_decrypt(const unsigned char *in, unsigned char *out)
{
    unsigned i;

    for (i = 0; i < SAVE_SIZE; i++)
        out[i] = (unsigned char)((unsigned char)(in[i] - k2[i]) ^ k1[i]);
}

void save_encrypt(const unsigned char *in, unsigned char *out)
{
    unsigned i;

    for (i = 0; i < SAVE_SIZE; i++)
        out[i] = (unsigned char)((in[i] ^ k1[i]) + k2[i]);
}

/*
 * Section 5. Keys are stable: they name what the format spec says about
 * each byte today, and the comments mark what is inferred or unknown.
 */
const struct field save_fields[] = {
    { "format", K_FORMAT, 0, 0, 0,
      "INI format version; silphsav reads only format 1.\n" },
    { "stored_stage", K_STAGE, B_STAGE, 0, 255,
      "byte 0, also written to check bytes 4 and 20: stage/progress as the\n"
      "file stores it, one more than the game's in-memory value (stored 1\n"
      "and 2 both load as 1). Documented range 1-21. The mechanics are\n"
      "verified; that in-memory N means stage N is [inferred].\n" },
    { "weapon_1", K_BYTE, 1, 1, 255,
      "byte 1: weapon selection, packed nibbles; new game 0xFF [inferred]\n" },
    { "weapon_2", K_BYTE, 2, 1, 255,
      "byte 2: second weapon selection, as byte 1 [inferred]\n" },
    { "counter_a", K_BYTE, 3, 0, 255,
      "byte 3: counter incremented in play; compared against 3 to enable\n"
      "bytes 6 and 7 [inferred]\n" },
    { "equip_level", K_BYTE, 5, 0, 255,
      "byte 5: equipment level, set from per-stage presets and drawn as\n"
      "N-1 icons [inferred]\n" },
    { "equip_slot_1", K_BYTE, 6, 0, 255,
      "byte 6: equipment/weapon slot, set by per-stage presets [inferred]\n" },
    { "equip_slot_2", K_BYTE, 7, 0, 255,
      "byte 7: equipment/weapon slot, set by per-stage presets [inferred]\n" },
    { "counter_b", K_BYTE, 8, 0, 255,
      "byte 8: counter, set to 15 in places [unknown]\n" },
    { "equip_value_1", K_BYTE, 9, 0, 255,
      "byte 9: equipment value, preset 4 [inferred]\n" },
    { "equip_value_2", K_BYTE, 10, 0, 255,
      "byte 10: equipment value, preset 4 [inferred]\n" },
    { "score", K_SCORE, B_SCORE, 0, 0,
      "bytes 11-16: score, 0-999999, stored as six decimal digits, ones\n"
      "digit first (verified). The screen may add fixed trailing zeros\n"
      "[inferred].\n" },
    { "icon4_flag", K_BYTE, 17, 0, 255,
      "byte 17: flag; non-zero shows status icon 4 [inferred]\n" },
    { "shield", K_BYTE, B_SHIELD, 0, SHIELD_MAX,
      "byte 18: shield/ships gauge, 0-6 (range verified); new game 6,\n"
      "drawn as N icons [inferred]\n" },
    { "icon5_flag", K_BYTE, 19, 0, 255,
      "byte 19: flag; non-zero shows status icon 5 [inferred]\n" },
    { "icon3_flag", K_BYTE, 21, 0, 255,
      "byte 21: flag; non-zero shows status icon 3 [inferred]\n" },
    { "damage_flags", K_BYTE, 22, 1, 255,
      "byte 22: bit flags 0x01, 0x02, 0x04 set in play, possibly damage\n"
      "states [inferred]\n" },
    { "counter_c", K_BYTE, 23, 0, 255,
      "byte 23: counter, incremented and decremented in play [unknown]\n" },
    { "transient", K_BYTE, 24, 0, 255,
      "byte 24: value set to 0xFF in play [unknown]\n" },
    { "padding", K_BYTE, 25, 0, 255,
      "byte 25: not referenced by the game (verified); kept as it is\n" }
};

const unsigned save_nfields = sizeof save_fields / sizeof save_fields[0];

unsigned save_loaded_stage(unsigned stored)
{
    return stored == 1 ? 1 : (stored - 1) & 0xff;
}

unsigned long save_score(const unsigned char *p)
{
    unsigned long score = 0;
    int i;

    for (i = SCORE_DIGITS - 1; i >= 0; i--)
        score = score * 10 + p[B_SCORE + i];
    return score;
}

/* Appends the decimal V to S. */
static void cat_num(char *s, unsigned long v)
{
    libc16_ultoa(v, s + strlen(s), 10);
}

const char *save_check(const unsigned char *p, char *msg)
{
    unsigned i;

    if (p[B_CHECK1] != p[B_STAGE] || p[B_CHECK2] != p[B_STAGE]) {
        strcpy(msg, "check bytes differ (byte 0 = ");
        cat_num(msg, p[B_STAGE]);
        strcat(msg, ", byte 4 = ");
        cat_num(msg, p[B_CHECK1]);
        strcat(msg, ", byte 20 = ");
        cat_num(msg, p[B_CHECK2]);
        strcat(msg, "); the game would ignore this file");
        return msg;
    }
    for (i = 0; i < SCORE_DIGITS; i++) {
        if (p[B_SCORE + i] > 9) {
            strcpy(msg, "score digit in byte ");
            cat_num(msg, B_SCORE + i);
            strcat(msg, " is ");
            cat_num(msg, p[B_SCORE + i]);
            strcat(msg, ", not 0-9");
            return msg;
        }
    }
    if (p[B_SHIELD] > SHIELD_MAX) {
        strcpy(msg, "shield (byte 18) is ");
        cat_num(msg, p[B_SHIELD]);
        strcat(msg, ", not 0-6");
        return msg;
    }
    return 0;
}
