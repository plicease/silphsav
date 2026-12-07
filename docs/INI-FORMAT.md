# silphsav INI format, version 1

`silphsav -d` turns a Silpheed (DOS v2.2) save file into this text so
that it can be read and edited. [`SILPHEED-SAVE-FORMAT.md`](SILPHEED-SAVE-FORMAT.md)
is the authority for the save file itself; this document only says how
its 26 decoded bytes are written as text.

## Lossless

For a valid save (below), the INI holds every one of the 26 decoded
bytes. None is changed, normalised or left out, unknown fields and the
padding byte included. The three bytes that are always equal (0, 4 and
20) appear once, as `stored_stage`, and the six score digits (11-16)
appear once, as `score`. Encoding the INI again gives back the same 26
bytes.

## Valid saves

`silphsav -d` decodes only a valid save, and otherwise writes nothing to
OUTPUT and exits with status 1. A save is valid when:

- the file is exactly 26 bytes;
- decoded, bytes 0, 4 and 20 are equal (the game ignores the file
  otherwise; format spec section 3);
- each score digit, bytes 11-16, is 0-9;
- the shield, byte 18, is 0-6 (format spec section 6).

A stored stage outside the documented 1-21 is still valid; the INI notes
it in a comment.

## The text

The INI is ASCII with CR LF line ends, the DOS convention. It has
comment lines, which start with `;`, blank lines, and one section,
`[save]`, which holds one `KEY = VALUE` line per key. The keys are
always written in the order below. Each has a comment above it giving
the byte offsets it holds and what is known of its meaning:
"(verified)" was read from the game's code, while "[inferred]" and
"[unknown]" are not confirmed and may change in a later version of this
document. The key names are fixed, whatever is learned of their
meanings later.

Values are decimal, except for those marked hex below, which are
written as `0x` and two upper-case hex digits.

| Key | Bytes | Written as | Range | Meaning |
|---|---|---|---|---|
| `format` | - | decimal | 1 | This INI format's version |
| `stored_stage` | 0 (and 4, 20) | decimal | 0-255 | Stage/progress as stored (see below) |
| `weapon_1` | 1 | hex | 0-255 | Weapon selection, packed nibbles [inferred] |
| `weapon_2` | 2 | hex | 0-255 | Second weapon selection [inferred] |
| `counter_a` | 3 | decimal | 0-255 | Counter incremented in play [inferred] |
| `equip_level` | 5 | decimal | 0-255 | Equipment level [inferred] |
| `equip_slot_1` | 6 | decimal | 0-255 | Equipment/weapon slot [inferred] |
| `equip_slot_2` | 7 | decimal | 0-255 | Equipment/weapon slot [inferred] |
| `counter_b` | 8 | decimal | 0-255 | Counter [unknown] |
| `equip_value_1` | 9 | decimal | 0-255 | Equipment value [inferred] |
| `equip_value_2` | 10 | decimal | 0-255 | Equipment value [inferred] |
| `score` | 11-16 | decimal | 0-999999 | Score (verified) |
| `icon4_flag` | 17 | decimal | 0-255 | Status icon 4 flag [inferred] |
| `shield` | 18 | decimal | 0-6 | Shield/ships gauge; range verified, meaning [inferred] |
| `icon5_flag` | 19 | decimal | 0-255 | Status icon 5 flag [inferred] |
| `icon3_flag` | 21 | decimal | 0-255 | Status icon 3 flag [inferred] |
| `damage_flags` | 22 | hex | 0-255 | Bit flags 0x01, 0x02, 0x04 [inferred] |
| `counter_c` | 23 | decimal | 0-255 | Counter [unknown] |
| `transient` | 24 | decimal | 0-255 | Value set to 0xFF in play [unknown] |
| `padding` | 25 | decimal | 0-255 | Not used by the game (verified) |

### `stored_stage`

Byte 0 is the stage or progress value **as the file stores it**, which
is one more than the value the game keeps in memory (format spec
section 4, verified):

- When saving, the game writes its in-memory value plus 1.
- When loading, it subtracts 1 unless the stored value is 1, so stored
  1 and stored 2 both load as in-memory 1. Stored 0 would load as 255.
- Bytes 4 and 20 are copies of byte 0 that the game checks on loading;
  they are not separate keys.

So the INI keeps the stored value, which is what the file holds, and the
comment above it gives the in-memory value it loads as. The documented
range is 1-21 (in-memory 1-20, matching the game's 20 stages); a value
outside it gets a second comment line. Whether in-memory N means "stage
N" or "N - 1 stages cleared" is **not confirmed** [inferred]; the INI
does not claim either.

### `score`

Bytes 11-16 hold one decimal digit each, ones digit first: byte 11 is
the ones and byte 16 the hundred-thousands. The INI gives the number
they make, 0-999999. The game may show the score with fixed trailing
zeros [inferred].

## Example

The shipped `DEFAULT.SAV` (format spec section 2's test vector) decodes
to the text in `tests/default.ini` in silphsav's source repository
(stored there with LF line ends).
