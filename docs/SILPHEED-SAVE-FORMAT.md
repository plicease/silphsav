# Silpheed (DOS, Sierra 1989, v2.2) — save file format spec

Spec for writing a tool that decodes, edits and re-encodes Silpheed save files.
Derived from disassembly of `silpheed/S.EXE` (153,114 bytes; the original is
kept unmodified as `silpheed/S.EXE.orig`). Code addresses below are **file
offsets** in `S.EXE`; data addresses are offsets in the game's data segment
(DS), which begins at file offset `0x1C160`.

Statements are tagged **[verified]** (read directly from the code) or
**[inferred]** (best guess from how the code uses the value; not confirmed by
running the game).

## 1. Files

| File           | Purpose                                                              |
|----------------|----------------------------------------------------------------------|
| `SILPHIGH.SAV` | "High" save: written only when progress ≥ the best so far [verified] |
| `SILPLAST.SAV` | "Last" save: written unconditionally when saving to it [verified]    |
| `DEFAULT.SAV`  | Fresh-game template; identical bytes to the shipped `.SAV` files. Not referenced by name in `S.EXE` (probably copied by the install batch files) [inferred] |

The game opens them by the lowercase names `silphigh.sav` / `silplast.sav` in
the current directory. DOS is case-insensitive, so either case works.

All three are **exactly 26 bytes**. The tool must reject or refuse to produce
any other length. The loader does not check how many bytes it read, so a short
file leaves stale buffer contents in the record [verified].

## 2. Cipher

Per-byte, position-dependent, no chaining. For index `i` in `0..25`:

```
encode:  C[i] = ((P[i] XOR K1[i]) + K2[i]) mod 256
decode:  P[i] = ((C[i] - K2[i]) mod 256) XOR K1[i]
```

`K1` is DS:004B, which is the first 26 bytes of the ASCII string
`marriedonapril221978whatadayfortwopeople!`:

```
K1 = "marriedonapril221978whatad"
   = 6d 61 72 72 69 65 64 6f 6e 61 70 72 69 6c 32 32 31 39 37 38 77 68 61 74 61 64
```

`K2` is DS:0075, which directly follows the string's NUL terminator. File
offset `0x1C1D5`:

```
K2 = 10 00 05 01 30 20 13 10 05 45 50 53 17 33 67 73 92 90 69 63 10 15 33 42 57 62
```

Encoder: `S.EXE` `0x190C`–`0x1932`. Decoders: `0x19E6`–`0x19FA` (full record)
and `0x198F`–`0x199A` (byte 0 only).

### Test vector (shipped `DEFAULT.SAV` / `SILPHIGH.SAV` / `SILPLAST.SAV`)

```
ciphertext: 7c 9e 92 73 98 84 77 7f 73 a6 c0 c5 80 9f 99 a5 c3 c9 9a 9b 86 7d 94 b6 b8 c6
plaintext:  01 ff ff 00 01 01 00 00 00 00 00 00 00 00 00 00 00 00 06 00 01 00 00 00 00 00
```

A correct implementation must decode the first line to the second, and encode
the second line back to the first.

## 3. Integrity rule (must hold or the game ignores the file)

After decoding, the loader (`0x19FD`–`0x1A0A`) requires:

```
P[0] == P[4] == P[20]
```

If this fails, the file is skipped and the in-memory state is left unchanged
[verified]. When the game saves, it copies byte 0 into bytes 4 and 20 just
before encrypting (`0x1913`, `0x1916`). Nothing else in the game reads or
writes bytes 4 or 20, so they exist only as check bytes [verified].

**Editor rule:** whenever byte 0 is changed, set bytes 4 and 20 to the same
value. Never expose 4 and 20 as independently editable fields.

## 4. The stage byte is stored as "+1"

- **On save** (`0x190C`, `0x1945`): the game increments its in-memory byte 0,
  writes the record, then decrements it again. So **stored = in-memory + 1**
  [verified].
- **On load** (`0x1A1A`–`0x1A21`): if stored byte 0 ≠ 1, the game decrements
  it. So stored 1 and stored 2 both load as in-memory 1 [verified].
- The "best progress" probe (`0x1957`) decodes only byte 0 and returns it
  **without** the −1 adjustment. If the file exists but can't be read, it
  returns 1 [verified].
- `SILPHIGH.SAV` is written only if `stored byte 0 ≥` the best value seen so
  far, kept at DS:0024 (`0x18DE`–`0x18E9`) [verified].
- If DS:5B78 == 1, saving is disabled entirely (`0x18D3`) [verified]. The
  routine at `0x1A84` sets this flag to 0. What sets it to 1 isn't traced.

The editor should present byte 0 as "stored stage value" and show the derived
in-memory value (`stored − 1`, or 1 if stored is 1). Whether in-memory 1 means
stage 1 is **[inferred]**. The code compares in-memory byte 0 against 20
(`0x7A63`), which matches the game's 20 stages.

## 5. Field map (plaintext, 26 bytes)

`mem` is the in-memory DS address the byte is loaded to (record base DS:03F8).

| Byte | mem   | Meaning | Confidence | Shipped value |
|------|-------|---------|------------|---------------|
| 0    | 03F8  | Stage / progress, stored +1 (see §4) | verified mechanics, inferred meaning | 01 |
| 1    | 03F9  | Weapon selection, packed nibbles. New game sets FF; forced to FF when stage ≥ 20 (`0x7A63`) | inferred | FF |
| 2    | 03FA  | Second weapon selection, same handling as byte 1 | inferred | FF |
| 3    | 03FB  | Counter, incremented in play (`0x540B`, `0x5452`). Compared against 3 to enable bytes 6/7 | inferred | 00 |
| 4    | 03FC  | **Check byte = byte 0** | verified | 01 |
| 5    | 03FD  | Equipment level; set from per-stage presets (`0x3DD0`…) and drawn as N−1 icons in the status display (`0x3CD8`) | inferred | 01 |
| 6    | 03FE  | Equipment/weapon slot, set by per-stage presets | inferred | 00 |
| 7    | 03FF  | Equipment/weapon slot, set by per-stage presets | inferred | 00 |
| 8    | 0400  | Counter, set to 0x0F in places (`0x540F`) | unknown | 00 |
| 9    | 0401  | Equipment value, preset 4 | inferred | 00 |
| 10   | 0402  | Equipment value, preset 4 | inferred | 00 |
| 11   | 0403  | **Score digit, least significant** (0–9) | verified (display + overflow code) | 00 |
| 12   | 0404  | Score digit (0–9) | verified | 00 |
| 13   | 0405  | Score digit (0–9) | verified | 00 |
| 14   | 0406  | Score digit (0–9) | verified | 00 |
| 15   | 0407  | Score digit (0–9) | verified | 00 |
| 16   | 0408  | **Score digit, most significant** (0–9) | verified | 00 |
| 17   | 0409  | Flag; when non-zero, status icon #4 is shown (`0x3D00`) | inferred | 00 |
| 18   | 040A  | Shield / ships gauge: new game = 6; capped at 6 when increased (`0x5756`); decremented on damage (`0x5479`); drawn as N icons | inferred (range 0–6 verified) | 06 |
| 19   | 040B  | Flag; when non-zero, status icon #5 is shown | inferred | 00 |
| 20   | 040C  | **Check byte = byte 0** | verified | 01 |
| 21   | 040D  | Flag; when non-zero, status icon #3 is shown | inferred | 00 |
| 22   | 040E  | Bit flags OR'd during play: 0x01, 0x02, 0x04 (`0x54D9`…). Possibly damage states (the game has RIGHT/LEFT WEAPON and MAIN ENGINE DAMAGE messages) | inferred | 00 |
| 23   | 040F  | Counter, inc/dec during play | unknown | 00 |
| 24   | 0410  | Transient value, set to FF in play | unknown | 00 |
| 25   | 0411  | No references in code; padding | verified unused | 00 |

### Score encoding
Six decimal digits, one per byte, value 0–9, **little-endian by digit**: byte
11 is the ones digit and byte 16 is the hundred-thousands digit. When the score
overflows, the game sets all six to 9 (`0x42A4`–`0x42B1`). The on-screen score
may add fixed trailing zeros [inferred]. The editor should accept an integer
0–999999 and split it into digits.

## 6. Tool requirements

1. `decode <file>`: print the plaintext as hex plus a labelled field view.
   Report whether the integrity rule (§3) passes.
2. `encode <json|hex> <file>`: write exactly 26 bytes. Before writing,
   **force bytes 4 and 20 = byte 0**.
3. `edit <file> --stage N --score N --shield N [--byte IDX=VAL ...]`:
   decode, modify, re-sync check bytes, encode, then **decode the output again
   and verify** before replacing the file.
4. Validation:
   - All bytes 0–255.
   - Score digits 0–9.
   - Byte 18 in 0–6.
   - Stored stage in 1–21 (in-memory 1–20). Warn but allow beyond that.
5. Always back up the original (e.g. `SILPLAST.SAV.bak`) before overwriting.
6. Round-trip test: the §2 test vector must pass in both directions.
7. Fields marked inferred or unknown are best left at values seen in real saves.
   Raw `--byte` edits are for experimentation only.

## 7. Open questions (need in-game testing)

- Exact meaning of bytes 1–3, 5–10, 17, 19, 21–24.
- Which file the game loads at startup, and when each file is written. The
  callers of the save/load routines at `0x18CE` / `0x19AE` / `0x1957` aren't
  traced.
- Whether in-memory stage value N means "stage N" or "N−1 stages cleared".
- What sets DS:5B78 (disables saving) to 1.
