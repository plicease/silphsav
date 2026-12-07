# silphsav

Decode and encode save files of *Silpheed* (Sierra, 1989) for MS-DOS,
version 2.2, as a 16-bit DOS utility, `SILPHSAV.COM`, that runs on any
DOS from an 8086/8088 PC up.

The save format is documented in
[`docs/SILPHEED-SAVE-FORMAT.md`](docs/SILPHEED-SAVE-FORMAT.md).

**Status:** project bootstrap (M1). Only `--help` and `--version` work so
far; decoding (`-d`, M2) and encoding (`-e`, M3) follow, and nothing has
been released yet (see [Versions and releases](#versions-and-releases)).

## Usage

    silphsav --help       show help (also -h, -?)
    silphsav --version    show version

The exit code (DOS errorlevel) is 0 on success and 1 for a missing
operation, a bad option or an extra operand. Diagnostics go to standard
error.

## Building

silphsav follows the conventions of
[gr-dos/hello16](https://github.com/gr-dos/hello16), "layout 1: C only",
except for the deviations listed below. Everything is built and tested
on a Linux host with GNU make. The C source is cross-compiled with the
Linux-hosted Open Watcom toolchain and linked with
[libc16](https://github.com/gr-dos/libc16) only (no Open Watcom runtime
or headers), for the small model and the 8086 instruction set (`-0`).

Requirements: GNU make, `curl`, `unzip`, `sha256sum` and `xz` (to fetch
libc16 and Open Watcom), `dosbox-x` (for `make test`), `zip` (for
`make dist`) and `jq` (for `tests/release.sh`). On Debian or Ubuntu:

    sudo apt-get install make curl unzip xz-utils coreutils dosbox-x zip jq

Then:

    make             # build SILPHSAV.COM
    make test        # run the DOS smoke test under DOSBox-X
    make dist        # build build/silphsav-VERSION.zip
    make distcheck   # build it and check its layout
    make clean       # remove build outputs (keeps the fetched toolchain)
    make distclean   # also remove build/

### libc16 and Open Watcom

By default `make` runs `scripts/fetch-libc16`, which downloads the libc16
release pinned in that script (`libc16-VERSION.zip`), checks it against
the SHA-256 written there before unpacking it, and unpacks it into
`build/libc16`. The release's `tools/fetch-watcom` then fetches the Open
Watcom snapshot libc16 was built with into `build/tools`, also checked by
SHA-256. To move to a newer libc16, set `version` and `sha256` in
`scripts/fetch-libc16` to the new release's (its `.sha256` asset), both
in the same change.

To build against a local libc16 checkout instead (built with its own
`make`), point `LIBC16_ROOT` at it:

    make LIBC16_ROOT=../libc16
    make test LIBC16_ROOT=../libc16

### Tests

`make test` runs `tests/run.sh`, which needs `dosbox-x` on the host
(override with `DOSBOX=`; set `KEEP=1` to keep the work directory). It
writes one batch file holding every DOS-side step, runs it in a headless
DOSBox-X, and checks each step's errorlevel and standard output on the
host. DOS cannot redirect standard error, so diagnostics are not checked
there. DOSBox-X does not prove the 8086/8088 instruction baseline; that
is checked separately (M4).

`make distcheck` runs `tests/dist.sh` on the release ZIP: its entries
are exactly the expected ones (with `docs/` kept), every entry has the
fixed time, every relative link in the packaged `README.md` resolves
inside the ZIP, and the packaged program is the one built.

`tests/release.sh` tests `scripts/release`'s decisions against stub
`git` and `gh` (no network); see below.

### Reproducibility

CI and releases build only from the pinned, checksummed libc16 release
and Open Watcom snapshot, never from a branch. Building the same commit
gives the same `SILPHSAV.COM`, and `make dist` fixes file times and entry
order so that the ZIP is the same too.

## Versions and releases

The version is the one line in `VERSION`; the `Makefile` compiles it in,
`silphsav --version` prints it, and `make test` checks that they match.
Versions are MS-DOS style: `0.01`, `0.02`, ... `1.00`, `1.01`.

`.github/workflows/release.yml` runs on every push to `main` (always a PR
merge). To release, bump `VERSION` in the PR. `VERSION` `0.00` is never
released.

A release of a version is complete when the tag `v<VERSION>`, a
published GitHub release for it, and both assets (`SILPHSAV.COM` and
`silphsav-VERSION.zip`) all exist. `scripts/release plan` checks each of
them; if the release is complete it does nothing (as when `VERSION` is
unchanged). Otherwise the workflow builds, tests and packages the commit
to release (the merge commit for a new version, or the tagged commit if
the tag already exists) and `scripts/release publish` adds only what is
missing: the tag, then the release, then each missing asset. It never
moves a tag or replaces an uploaded asset. A failed lookup (network,
authentication, rate limit) fails the run instead of counting as
"missing".

**Recovering from a failed release.** Re-run the failed workflow run
(Actions, "Re-run failed jobs"), or run the release workflow by hand
(`gh workflow run release.yml`) while `main`'s `VERSION` is still that
version: it carries on from where the failure stopped. The script stops
and asks for a person when it finds something it should not fix by
itself: a draft release or more than one release for the version, an
asset that did not finish uploading (delete it from the release), or a
tag at a commit other than the one being released. Releases are independent GitHub
releases of this repository only; silphsav is not registered with or
published through dist16.

## Repository rules

`main` only changes by merging a pull request. Its branch protection,
the same as hello16's:

- requires a pull request before merging (no direct pushes; no approving
  review required),
- requires the `test` status check from `ci.yml`, from GitHub Actions
  (`app_id` 15368), to pass,
- applies to administrators too (`enforce_admins`),
- disallows force pushes and deletion.

To set it:

    gh api -X PUT repos/plicease/silphsav/branches/main/protection --input - <<'EOF'
    {"required_status_checks":{"strict":false,"checks":[{"context":"test","app_id":15368}]},
     "enforce_admins":true,
     "required_pull_request_reviews":{"required_approving_review_count":0},
     "restrictions":null,"allow_force_pushes":false,"allow_deletions":false}
    EOF

## Deviations from hello16

- **A `.COM` name on an MZ executable.** The program is `SILPHSAV.COM`,
  but libc16 supports only the small, compact and large models, not the
  tiny model a true `.COM` image needs (libc16's `docs/DESIGN.md`,
  non-goals and decision 11). `SILPHSAV.COM` is therefore a small-model
  MZ executable with a `.COM` name. DOS (2.0 and later) loads a program
  by its `MZ` signature, not its extension, so it runs the same either
  way; `COMMAND.COM` just finds it before any `SILPHSAV.EXE`.
- **No `--version` package name.** hello16 prints
  `hello (dos-hello16) VERSION`; the program and package here have the
  same name, so `silphsav --version` prints `silphsav VERSION`.
- **`VERSION` starts at `0.00`.** hello16 starts at `0.01` and releases
  every new version on merge. silphsav is not released until decoding and
  encoding are done and tested (M4), so `VERSION` is `0.00` until then and
  `release.yml` never publishes `0.00`. The first release bumps it to
  `0.01`.
- **A release ZIP.** Besides the program, releases carry
  `silphsav-VERSION.zip` (`make dist`) with the program, this README,
  `LICENSE` and `docs/SILPHEED-SAVE-FORMAT.md`, in a `silphsav-VERSION/`
  directory. CI builds and checks it (`make distcheck`) on every PR as
  well.
- **A release workflow that can recover.** hello16's `release.yml`
  treats an existing tag as a finished release, so a failure after
  tagging is never retried (gr-dos/hello16#5). Here `scripts/release`
  checks the tag, the release and its assets, and adds what is missing.
  The workflow can also be run by hand (`workflow_dispatch`).
- **`make distclean`.** hello16's `clean` keeps `build/`; so does this
  one, and `distclean` also removes it.
- **No `asm/`.** silphsav is C only (hello16's layout 1), so there is no
  NASM build.

## Files

- `silphsav.c`: the program
- `Makefile`: Open Watcom and libc16 build (`make`, `make test`,
  `make dist`, `make distcheck`, `make clean`, `make distclean`)
- `scripts/fetch-libc16`: fetch the pinned libc16 release
- `scripts/release`: decide on and carry out a release (run by
  `release.yml`)
- `VERSION`: the version, compiled in and printed by `--version`
- `tests/run.sh`: the DOS smoke test, run under DOSBox-X by `make test`
- `tests/dist.sh`: the release ZIP layout check, run by `make distcheck`
- `tests/release.sh`: tests of `scripts/release`, run by CI
- `.github/workflows/ci.yml`: build, test, package and check, and test
  the release script, on PRs and pushes to `main`
- `.github/workflows/release.yml`: tag and release when `VERSION` names a
  version without a complete release
- `docs/SILPHEED-SAVE-FORMAT.md`: the Silpheed save file format

## License

MIT. See `LICENSE`.
