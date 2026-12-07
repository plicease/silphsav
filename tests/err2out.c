/*
 * err2out - run a program with its standard error on standard output
 *
 * DOS's COMMAND.COM cannot redirect standard error, so tests/run.sh runs
 *   ERR2OUT PROGRAM ARG... >FILE
 * to capture both. The exit status is PROGRAM's, or 255 if it could
 * not be run.
 *
 * usage: ERR2OUT PROGRAM [ARG...]
 */

#include <stdio.h>
#include <io.h>
#include <process.h>

int main(int argc, char **argv)
{
    int rc;

    if (argc < 2) {
        fputs("usage: err2out PROGRAM [ARG...]\n", stderr);
        return 255;
    }
    if (dup2(1, 2) != 0) {
        fputs("err2out: dup2 failed\n", stdout);
        return 255;
    }
    rc = spawnv(P_WAIT, argv[1], argv + 1);
    if (rc < 0) {
        fputs("err2out: cannot run ", stdout);
        fputs(argv[1], stdout);
        fputs("\n", stdout);
        return 255;
    }
    return rc;
}
