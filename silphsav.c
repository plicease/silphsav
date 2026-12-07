/*
 * silphsav - decode and encode Silpheed save files
 *
 * For 16-bit MS-DOS on any 8086/8088 or later (Open Watcom C with
 * libc16). The save format is documented in
 * docs/SILPHEED-SAVE-FORMAT.md and the INI form in docs/INI-FORMAT.md.
 *
 *   silphsav -d [INPUT [OUTPUT]]    save file -> INI text
 *
 * An omitted operand, or "-", is standard input or output. The whole
 * input is read and checked before OUTPUT is opened, so a bad input
 * never creates or truncates OUTPUT.
 */

#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <io.h>
#include <dos.h>

#include "save.h"

#ifndef VERSION
#define VERSION   "unknown"
#endif

#define INI_MAX   3072      /* the largest INI text written */

static const char *progname = "silphsav";

/* Writes "silphsav: [NAME: ]MSG[: DETAIL]" to standard error. */
static void error(const char *name, const char *msg, const char *detail)
{
    fputs(progname, stderr);
    fputs(": ", stderr);
    if (name) {
        fputs(name, stderr);
        fputs(": ", stderr);
    }
    fputs(msg, stderr);
    if (detail) {
        fputs(": ", stderr);
        fputs(detail, stderr);
    }
    fputs("\n", stderr);
}

static void try_help(void)
{
    fputs("Try 'silphsav --help' for more information.\n", stderr);
}

/* Writes "silphsav: WHAT 'ARG'" and the --help hint to standard error. */
static void bad_arg(const char *what, const char *arg)
{
    fputs(progname, stderr);
    fputs(": ", stderr);
    fputs(what, stderr);
    fputs(" '", stderr);
    fputs(arg, stderr);
    fputs("'\n", stderr);
    try_help();
}

static void usage(FILE *fp)
{
    fputs(
        "Usage: silphsav -d [INPUT [OUTPUT]]\n"
        "Decode and encode Silpheed (Sierra, 1989, DOS v2.2) save files.\n"
        "\n"
        "  -d             decode the 26-byte save file INPUT to INI text\n"
        "  -h, --help     display this help and exit\n"
        "      --version  output version information and exit\n"
        "\n"
        "With no INPUT, or when INPUT is -, read standard input. With no\n"
        "OUTPUT, or when OUTPUT is -, write standard output. OUTPUT is not\n"
        "opened unless INPUT is valid. Exit status is 0 on success and 1 on\n"
        "any error.\n", fp);
}

/* The name to show in messages for the operand PATH (null: standard). */
static const char *shown(const char *path, int output)
{
    if (path)
        return path;
    return output ? "standard output" : "standard input";
}

/*
 * The canonical name of PATH (INT 21h 60h, DOS 3 and later) in OUT, of
 * at least 128 bytes. Returns 0, or -1 if DOS cannot give one.
 */
static int truename(const char *path, char *out)
{
    union REGS r;
    struct SREGS s;
    const char __far *in = path;
    char __far *o = out;

    r.h.ah = 0x30;                  /* DOS version, in AL */
    intdos(&r, &r);
    if (r.h.al < 3)
        return -1;
    r.h.ah = 0x60;
    r.x.si = FP_OFF(in);
    r.x.di = FP_OFF(o);
    s.ds = FP_SEG(in);
    s.es = FP_SEG(o);
    s.cs = s.ss = s.ds;
    int86x(0x21, &r, &r, &s);
    return r.x.cflag ? -1 : 0;
}

/* Whether A and B name the same file. */
static int same_file(const char *a, const char *b)
{
    char ta[128], tb[128];

    if (truename(a, ta) == 0 && truename(b, tb) == 0)
        return stricmp(ta, tb) == 0;
    return stricmp(a, b) == 0;
}

/*
 * Reads PATH (null: standard input, in binary mode) into BUF, which
 * holds SIZE bytes. Returns the number of bytes read, SIZE + 1 if
 * there were more than SIZE, or -1 after writing a message.
 */
static long read_input(const char *path, unsigned char *buf, unsigned size)
{
    FILE *fp;
    unsigned n = 0;
    unsigned char extra;
    long total;

    if (path) {
        fp = fopen(path, "rb");
        if (!fp) {
            error(path, "cannot open", strerror(errno));
            return -1;
        }
    } else {
        fp = stdin;
        setmode(fileno(stdin), O_BINARY);
    }

    while (n < size) {
        unsigned got = fread(buf + n, 1, size - n, fp);

        if (got == 0)
            break;
        n += got;
    }
    total = n;
    if (n == size && fread(&extra, 1, 1, fp) == 1)
        total = (long)size + 1;
    if (ferror(fp)) {
        error(shown(path, 0), "read error", strerror(errno));
        total = -1;
    }
    if (path)
        fclose(fp);
    return total;
}

/*
 * Writes LEN bytes of DATA to PATH (null: standard output), in binary
 * mode. Returns 0, or -1 after writing a message; a file that could
 * not be written whole is removed.
 */
static int write_output(const char *path, const void *data, unsigned len)
{
    FILE *fp;
    int bad;

    if (path) {
        fp = fopen(path, "wb");
        if (!fp) {
            error(path, "cannot create", strerror(errno));
            return -1;
        }
    } else {
        fp = stdout;
        fflush(stdout);
        setmode(fileno(stdout), O_BINARY);
    }

    bad = fwrite(data, 1, len, fp) != len;
    if (path)
        bad |= fclose(fp) != 0;
    else
        bad |= fflush(fp) != 0;
    if (bad) {
        error(shown(path, 1), "write error", strerror(errno));
        if (path)
            remove(path);
        return -1;
    }
    return 0;
}

static int decode(const char *in, const char *out)
{
    unsigned char cipher[SAVE_SIZE], plain[SAVE_SIZE];
    static char ini[INI_MAX];
    struct text t;
    char msg[80];
    const char *bad;
    long n;

    if (!in && isatty(fileno(stdin))) {
        error(0, "refusing to read a save file from the console", 0);
        try_help();
        return 1;
    }

    n = read_input(in, cipher, SAVE_SIZE);
    if (n < 0)
        return 1;
    if (n != SAVE_SIZE) {
        error(shown(in, 0), n > SAVE_SIZE
              ? "more than 26 bytes; a Silpheed save file is exactly 26"
              : "fewer than 26 bytes; a Silpheed save file is exactly 26", 0);
        return 1;
    }

    save_decrypt(cipher, plain);
    bad = save_check(plain, msg);
    if (bad) {
        error(shown(in, 0), bad, 0);
        return 1;
    }

    t.buf = ini;
    t.len = 0;
    t.size = sizeof ini;
    t.full = 0;
    decode_ini(plain, &t);
    if (t.full) {
        error(0, "internal error: INI text too long", 0);
        return 1;
    }
    return write_output(out, ini, t.len) == 0 ? 0 : 1;
}

int main(int argc, char **argv)
{
    const char *ops[2];
    int nops = 0;
    int mode = 0;
    int options = 1;
    const char *in, *out;
    int i;

    for (i = 1; i < argc; i++) {
        const char *a = argv[i];

        if (options && a[0] == '-' && a[1] != '\0') {
            if (strcmp(a, "--") == 0) {
                options = 0;
            } else if (strcmp(a, "--help") == 0 || strcmp(a, "-h") == 0 ||
                       strcmp(a, "-?") == 0) {
                usage(stdout);
                return 0;
            } else if (strcmp(a, "--version") == 0) {
                fputs("silphsav " VERSION "\n", stdout);
                return 0;
            } else if (strcmp(a, "-d") == 0) {
                mode = 'd';
            } else {
                bad_arg("unrecognized option", a);
                return 1;
            }
        } else if (nops == 2) {
            bad_arg("extra operand", a);
            return 1;
        } else {
            ops[nops++] = a;
        }
    }

    if (!mode) {
        error(0, "no operation given (-d)", 0);
        try_help();
        return 1;
    }

    in = nops >= 1 && strcmp(ops[0], "-") != 0 ? ops[0] : 0;
    out = nops >= 2 && strcmp(ops[1], "-") != 0 ? ops[1] : 0;
    if (in && out && same_file(in, out)) {
        error(out, "is the same file as INPUT; write to another file", 0);
        return 1;
    }

    return decode(in, out);
}
