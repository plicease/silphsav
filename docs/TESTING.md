# How silphsav is tested

This records what has been verified, and how. It separates what is
checked automatically, by emulation or by static analysis, from testing
on real hardware and with the game itself.

## Summary

| What | How | Status |
|---|---|---|
| Decoding and encoding, every option and error | `make test`: `SILPHSAV.COM` run under DOSBox-X | Passes in CI on every PR |
| The same, on an emulated 8086 | `make test-8086`: DOSBox-X with `cputype=8086` | Passes in CI on every PR |
| 8086/8088 instructions only | `make check-8086`: disassembly of every linked module | Passes in CI on every PR |
| Release ZIP layout | `make distcheck` | Passes in CI on every PR |
| Real 8086/8088 or other PC hardware | By hand | **Not yet tested** |
| Saves the game wrote, loaded back by the game | By hand | **Not yet tested** |

The game is not distributed with silphsav or used by its tests. The only
real save data in the tests is the format spec's 26-byte test vector,
the bytes of the game's shipped `DEFAULT.SAV`.

## Emulator tests (`make test`, `make test-8086`)

`tests/run.sh` runs the real `SILPHSAV.COM` under a headless DOSBox-X,
from one batch file. Each step records the program's errorlevel and its
standard output, and the host checks them afterwards. Standard error is
captured through `tests/ERR2OUT.EXE`, as DOS cannot redirect it. The
save fixtures are built on the host by `tests/cipher.sh`. That is the
format spec's cipher written in shell, apart from the C code, and is
itself checked against the spec's test vector in both directions.

They cover:

- **The test vector:** decodes to exactly `tests/default.ini`, and
  encodes back to exactly its 26 bytes.
- **Every byte:** a save with every independent byte set, nonzero
  padding and the unknown fields included, decodes to the expected
  values and encodes back byte for byte. Its encoded form contains CR,
  LF, `^Z` and NUL.
- **Round trips:** six generated valid saves (random bytes, then the
  validity rules applied) decode and encode back to the same 26 bytes,
  through files, through standard input and output, and through a DOS
  pipe.
- **Check bytes:** bytes 4 and 20 are rebuilt from `stored_stage` on
  encoding, and a save whose check bytes differ is refused.
- **Score boundaries:** 0 and 999999 are accepted, 1000000 is refused,
  and a score digit outside 0-9 is refused.
- **Shield:** 0 and 6 are accepted, 7 is refused.
- **Stage semantics:** the "loads as in-memory N" comment, including
  stored 1 and 2 both loading as 1 and stored 0 as 255. A stage outside
  1-21 is encoded with a warning.
- **Malformed input:** short, long and empty saves; duplicate, missing
  and unknown keys; malformed, overflowing and out-of-range values; an
  unsupported format version; bad sections, characters and line lengths;
  an oversized INI.
- **Text conventions:** CRLF and LF line ends, `^Z`, a last line with
  no line end, comments, blanks, case, and key order.
- **Input and output:** explicit paths, `-`, standard input and output
  in binary mode, `--`, INPUT and OUTPUT naming the same file, and
  console refusal.
- **OUTPUT safety:** OUTPUT is replaced only after the new file is
  written. An existing file is kept on a full disk (a floppy image made
  with mtools). Read-only files, directories and devices are tested.
- **Diagnostics:** every error message exactly, on standard error only,
  and the errorlevel of every step.

`make test-8086` runs the same suite with DOSBox-X's CPU type set to
8086. Its step 0 runs a probe that reads the FLAGS register, which
differs between an 8086 and later CPUs, and checks that the CPU really
is an 8086. Under DOSBox-X's 8086 type, instructions added with the
80186 do not do what they do on later CPUs. A `SILPHSAV.COM` built for
the 80186 (`-1`) passes `make test` but fails `make test-8086`: it hangs
the emulated 8086, and the run is stopped after 300 seconds.

## The 8086/8088 instruction baseline (`make check-8086`)

DOSBox-X's default CPU runs 386 instructions, so passing `make test`
does not show that the program runs on an 8086. Its 8086 emulation is
evidence too, but only for the code paths the tests reach.
`scripts/check-8086` checks every instruction, in every module the
linker put into `SILPHSAV.COM`: silphsav's own objects and each libc16
member, extracted from `LIBC16.LIB`. These modules are taken from the
link map. Each module is disassembled with Open Watcom's `wdis`, and
every instruction must be an 8086 one. Specifically:

- There are no 80186 additions (`push` with an immediate, `pusha`,
  `enter`, shifts by an immediate count other than 1, `imul` with an
  immediate) and nothing of the 286 or later.
- No operand names a 32-bit register or FS/GS.

This is libc16's own rule for its members. `tests/check-8086.sh` tests
the checker itself against `tests/cpu186.asm`, which it must reject
line by line, as an object and as a library member, and against
`tests/cpu8086.asm`, which it must accept. Compiling silphsav with `-1`
in place of `-0` makes the check fail.

## Hardware and game testing

Neither has been done yet. When it is, record it here: the machine (CPU,
DOS version), the silphsav version, what was run and what happened, for
example:

| Date | silphsav | Machine | DOS | Test | Result |
|---|---|---|---|---|---|
| | | | | | |

The game tests that matter most are in the format spec's section 7,
"Open questions": the meaning of the [inferred] and [unknown] fields,
and of the stage value. Each needs a save edited with silphsav, loaded
by Silpheed v2.2, and the result observed.
