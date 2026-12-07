/*
 * silphsav - decode and encode Silpheed save files
 *
 * For 16-bit MS-DOS on any 8086/8088 or later (Open Watcom C with
 * libc16). The save format is documented in
 * docs/SILPHEED-SAVE-FORMAT.md and the INI form in docs/INI-FORMAT.md.
 *
 *   silphsav -d [INPUT [OUTPUT]]    save file -> INI text
 *   silphsav -e [INPUT [OUTPUT]]    INI text -> save file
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
#include <sys/stat.h>

#include <libc16.h>

#include <libc16.h>

#include "save.h"

#ifndef VERSION
#define VERSION   "unknown"
#endif

#define INI_MAX   3072      /* the largest INI text written */
#define INI_IN_MAX 8192     /* the largest INI text read */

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
        "  or:  silphsav -e [INPUT [OUTPUT]]\n"
        "Decode and encode Silpheed (Sierra, 1989, DOS v2.2) save files.\n"
        "\n"
        "  -d             decode the 26-byte save file INPUT to INI text\n"
        "  -e             encode the INI text INPUT to a 26-byte save file\n"
        "  -h, --help     display this help and exit\n"
        "      --version  output version information and exit\n"
        "\n"
        "With no INPUT, or when INPUT is -, read standard input. With no\n"
        "OUTPUT, or when OUTPUT is -, write standard output. OUTPUT is not\n"
        "changed unless INPUT is valid and the new file is written whole.\n"
        "Exit status is 0 on success and 1 on any error.\n", fp);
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
 * Reads PATH (null: standard input) into BUF, which holds SIZE bytes.
 * Standard input is read in binary mode, unless TEXT_CONSOLE is set and
 * it is the console, which is left in text mode for typing. Returns the
 * number of bytes read, SIZE + 1 if there were more than SIZE, or -1
 * after writing a message.
 */
static long read_input(const char *path, void *buffer, unsigned size,
                       int text_console)
{
    unsigned char *buf = buffer;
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
        if (!(text_console && isatty(fileno(stdin))))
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

/* Writes LEN bytes of DATA to the open handle FD. Returns 0 or -1. */
static int write_all(int fd, const void *data, unsigned len)
{
    return write(fd, data, len) == (int)len ? 0 : -1;
}

/*
 * Makes NAME, of at least PATH_SIZE bytes, the name of a file in PATH's
 * directory: SILPHnnn.TMP, nnn being N. Returns 0, or -1 if the name
 * would be too long.
 */
#define PATH_SIZE 144

static int sibling(const char *path, unsigned n, char *name)
{
    const char *s, *base = path;
    char num[5];

    for (s = path; *s; s++)
        if (*s == '\\' || *s == '/' || *s == ':')
            base = s + 1;
    if ((unsigned)(base - path) + 13 > PATH_SIZE)
        return -1;
    memcpy(name, path, (unsigned)(base - path));
    name[base - path] = '\0';
    libc16_ultoa(1000 + n, num, 10);    /* "1nnn": three digits */
    strcat(name, "SILPH");
    strcat(name, num + 1);
    strcat(name, ".TMP");
    return 0;
}

/*
 * Writes LEN bytes of DATA to standard output, in binary mode. Returns
 * 0, or -1 after writing a message.
 */
static int write_stdout(const void *data, unsigned len)
{
    int bad;

    fflush(stdout);
    setmode(fileno(stdout), O_BINARY);
    bad = fwrite(data, 1, len, stdout) != len;
    bad |= fflush(stdout) != 0;
    if (bad) {
        error(shown(0, 1), "write error", strerror(errno));
        return -1;
    }
    return 0;
}

/*
 * Writes LEN bytes of DATA to PATH (null: standard output), in binary
 * mode. Returns 0, or -1 after writing a message.
 *
 * A file is written whole or not at all, and an existing file is kept
 * unless the new one was written. The data goes to a new file beside
 * PATH, SILPHnnn.TMP. Only when that is written and closed is an
 * existing PATH renamed to another such name, the new file renamed to
 * PATH, and the old one removed; if the second rename fails, the first
 * is undone. (DOS cannot rename onto an existing file, so there is no
 * single step that replaces one.) A device, such as NUL or PRN, is
 * written directly.
 */
static int write_output(const char *path, const void *data, unsigned len)
{
    char tmp[PATH_SIZE], old[PATH_SIZE];
    unsigned attr, n;
    int fd, bad, exists = 0;

    if (!path)
        return write_stdout(data, len);

    fd = open(path, O_RDONLY | O_BINARY);
    if (fd >= 0) {
        int device = isatty(fd);

        close(fd);
        if (device) {
            fd = open(path, O_WRONLY | O_BINARY);
            if (fd < 0) {
                error(path, "cannot create", strerror(errno));
                return -1;
            }
            bad = write_all(fd, data, len);
            bad |= close(fd);
            if (bad) {
                error(path, "write error", strerror(errno));
                return -1;
            }
            return 0;
        }
        exists = 1;
    }
    if (_dos_getfileattr(path, &attr) == 0 &&
        (attr & (_A_RDONLY | _A_SUBDIR | _A_VOLID))) {
        error(path, "cannot create", strerror(EACCES));
        return -1;
    }

    /* The new file */
    for (n = 0; ; n++) {
        if (n == 1000 || sibling(path, n, tmp) != 0) {
            error(path, "cannot create", "no name for a temporary file");
            return -1;
        }
        fd = open(tmp, O_WRONLY | O_CREAT | O_EXCL | O_BINARY,
                  S_IREAD | S_IWRITE);
        if (fd >= 0)
            break;
        if (errno != EEXIST) {
            error(path, "cannot create", strerror(errno));
            return -1;
        }
    }
    bad = write_all(fd, data, len);
    bad |= close(fd);
    if (bad) {
        error(path, "write error", strerror(errno));
        remove(tmp);
        return -1;
    }

    if (!exists) {
        if (rename(tmp, path) != 0) {
            error(path, "cannot create", strerror(errno));
            remove(tmp);
            return -1;
        }
        return 0;
    }

    /* Replace the old file, keeping it until the new one is in place. */
    for (n = 0; ; n++) {
        if (n == 1000 || sibling(path, n, old) != 0) {
            error(path, "cannot replace", "no name for a temporary file");
            remove(tmp);
            return -1;
        }
        if (rename(path, old) == 0)
            break;
        if (errno != EACCES) {      /* EACCES: OLD exists; try another */
            error(path, "cannot replace", strerror(errno));
            remove(tmp);
            return -1;
        }
    }
    if (rename(tmp, path) != 0) {
        error(path, "cannot replace", strerror(errno));
        if (rename(old, path) == 0) {
            remove(tmp);
        } else {
            fputs(progname, stderr);
            fputs(": the old file is kept as ", stderr);
            fputs(old, stderr);
            fputs(" and the new one as ", stderr);
            fputs(tmp, stderr);
            fputs("\n", stderr);
        }
        return -1;
    }
    if (remove(old) != 0) {
        fputs(progname, stderr);
        fputs(": warning: cannot remove the old file, now ", stderr);
        fputs(old, stderr);
        fputs("\n", stderr);
    }
    return 0;
}

static int decode(const char *in, const char *out)
{
    unsigned char cipher[SAVE_SIZE], plain[SAVE_SIZE];
    static char ini[INI_MAX];
    struct text t;
    char msg[MSG_SIZE];
    const char *bad;
    long n;

    if (!in && isatty(fileno(stdin))) {
        error(0, "refusing to read a save file from the console", 0);
        try_help();
        return 1;
    }

    n = read_input(in, cipher, SAVE_SIZE, 0);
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

static int encode(const char *in, const char *out)
{
    static char ini[INI_IN_MAX];
    unsigned char plain[SAVE_SIZE], cipher[SAVE_SIZE], check[SAVE_SIZE];
    char msg[MSG_SIZE], num[12];
    const char *bad;
    const char *z;
    unsigned line;
    long n;

    if (!out && isatty(fileno(stdout))) {
        error(0, "refusing to write a binary save file to the console", 0);
        try_help();
        return 1;
    }

    n = read_input(in, ini, sizeof ini, 1);
    if (n < 0)
        return 1;
    if (n > (long)sizeof ini) {
        error(shown(in, 0), "larger than 8192 bytes; not a silphsav INI", 0);
        return 1;
    }
    z = memchr(ini, 0x1a, (unsigned)n);     /* ^Z ends a DOS text file */
    if (z)
        n = z - ini;

    bad = encode_ini(ini, (unsigned)n, plain, &line, msg);
    if (bad) {
        fputs(progname, stderr);
        fputs(": ", stderr);
        fputs(shown(in, 0), stderr);
        if (line) {
            fputs(":", stderr);
            fputs(libc16_ultoa(line, num, 10), stderr);
        }
        fputs(": ", stderr);
        fputs(bad, stderr);
        fputs("\n", stderr);
        return 1;
    }
    if (plain[B_STAGE] < STAGE_MIN || plain[B_STAGE] > STAGE_MAX) {
        fputs(progname, stderr);
        fputs(": ", stderr);
        fputs(shown(in, 0), stderr);
        fputs(": warning: stored_stage ", stderr);
        fputs(libc16_ultoa(plain[B_STAGE], num, 10), stderr);
        fputs(" is outside the documented range 1-21\n", stderr);
    }

    /* Encode, then decode the result again and check it. */
    save_encrypt(plain, cipher);
    save_decrypt(cipher, check);
    if (memcmp(check, plain, SAVE_SIZE) != 0 || save_check(check, msg)) {
        error(0, "internal error: the encoded save does not decode back", 0);
        return 1;
    }
    return write_output(out, cipher, SAVE_SIZE) == 0 ? 0 : 1;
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
            } else if (strcmp(a, "-d") == 0 || strcmp(a, "-e") == 0) {
                if (mode && mode != a[1]) {
                    error(0, "only one of -d and -e may be given", 0);
                    try_help();
                    return 1;
                }
                mode = a[1];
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
        error(0, "no operation given (-d or -e)", 0);
        try_help();
        return 1;
    }

    in = nops >= 1 && strcmp(ops[0], "-") != 0 ? ops[0] : 0;
    out = nops >= 2 && strcmp(ops[1], "-") != 0 ? ops[1] : 0;
    if (in && out && same_file(in, out)) {
        error(out, "is the same file as INPUT; write to another file", 0);
        return 1;
    }

    return mode == 'd' ? decode(in, out) : encode(in, out);
}
