/*
 * silphsav - decode and encode Silpheed save files
 *
 * For 16-bit MS-DOS on any 8086/8088 or later (Open Watcom C with
 * libc16).  The save format is documented in
 * docs/SILPHEED-SAVE-FORMAT.md.
 *
 * This is the M1 bootstrap: only --help and --version are implemented.
 * Decoding (-d) and encoding (-e) follow in later milestones.
 */

#include <stdio.h>
#include <string.h>

#ifndef VERSION
#define VERSION   "unknown"
#endif

static const char *progname = "silphsav";

/* Writes the --help hint to standard error. */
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
        "Usage: silphsav [OPTION]...\n"
        "Decode and encode Silpheed (Sierra, 1989, DOS v2.2) save files.\n"
        "\n"
        "  -h, --help     display this help and exit\n"
        "      --version  output version information and exit\n", fp);
}

int main(int argc, char **argv)
{
    int i;

    for (i = 1; i < argc; i++) {
        const char *a = argv[i];

        if (strcmp(a, "--help") == 0 || strcmp(a, "-h") == 0 ||
            strcmp(a, "-?") == 0) {
            usage(stdout);
            return 0;
        } else if (strcmp(a, "--version") == 0) {
            fputs("silphsav " VERSION "\n", stdout);
            return 0;
        } else if (a[0] == '-') {
            bad_arg("unrecognized option", a);
            return 1;
        } else {
            bad_arg("extra operand", a);
            return 1;
        }
    }

    fputs(progname, stderr);
    fputs(": no operation given\n", stderr);
    try_help();
    return 1;
}
