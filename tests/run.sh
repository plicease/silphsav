#!/bin/sh
#
# Test SILPHSAV.COM under DOSBox-X.
#
# The fixtures are made on the host, saves with tests/cipher.sh (the
# format spec's cipher, written apart from the C code). One batch file
# runs every DOS-side step, and the results are checked on the host
# afterwards. Each step N records silphsav's exit status in RN.TXT and
# its standard output in ON.TXT. DOS cannot redirect standard error, so
# steps that check diagnostics run silphsav under ERR2OUT.EXE
# (tests/err2out.c), which puts standard error on standard output.
# rc.bat uses goto rather than "if errorlevel N echo ... >file" because
# the DOSBox-X shell opens the redirection even when the test is false.
#
# To add a test: add a step to steps.bat (command, then "call rc N")
# and the matching rc/expect/check lines below.
#
# Needs mtools for the full-disk test's floppy image.
#
# Usage: tests/run.sh [path/to/SILPHSAV.COM [path/to/ERR2OUT.EXE]]
# Environment: DOSBOX (default dosbox-x), KEEP=1 to keep the work
#              directory.

set -u

top=$(cd "$(dirname "$0")/.." && pwd)
exe=${1:-$top/SILPHSAV.COM}
err2out=${2:-$top/tests/ERR2OUT.EXE}
DOSBOX=${DOSBOX:-dosbox-x}

command -v "$DOSBOX" >/dev/null || { echo "$DOSBOX not found" >&2; exit 2; }
command -v mformat >/dev/null || { echo "mtools not found" >&2; exit 2; }
[ -f "$exe" ] || { echo "$exe not found" >&2; exit 2; }
[ -f "$err2out" ] || { echo "$err2out not found" >&2; exit 2; }

. "$top/tests/cipher.sh"

work=$(mktemp -d "${TMPDIR:-/tmp}/silphsav.XXXXXX")
pass=0
fail=0
LC_ALL=C
export LC_ALL

ok()     { pass=$((pass + 1)); }
not_ok() { echo "FAIL: $*"; fail=$((fail + 1)); }

# check NAME COMMAND...
check() {
    name=$1
    shift
    if "$@"; then ok; else not_ok "$name"; fi
}

# ------------------------------------------------------------------
# the cipher helpers themselves, against the format spec's test vector

check "cipher.sh encodes the test vector" [ "$(encode $VEC_PLAIN)" = "$VEC_CIPHER" ]
check "cipher.sh decodes the test vector" [ "$(decode $VEC_CIPHER)" = "$VEC_PLAIN" ]

# ------------------------------------------------------------------
# fixtures

cd "$work" || exit 2
cp "$exe" SILPHSAV.COM
cp "$err2out" ERR2OUT.EXE

# crlf < LF text: the same with CR LF line ends
crlf() { sed 's/$/\r/'; }

crlf < "$top/tests/default.ini" > default.crl

# The shipped saves
bin $VEC_CIPHER > v.sav

# Every independent byte non-zero, the score's digits all different, and
# plaintext chosen so that the encoded bytes 22-25 are CR, LF, ^Z and
# NUL, which a text-mode read would change or stop at.
p22=$(plain_for 22 0d)
p23=$(plain_for 23 0a)
p24=$(plain_for 24 1a)
p25=$(plain_for 25 00)
FULL_PLAIN="15 3a c5 02 15 04 01 02 0f 04 03 04 05 06 07 08 09 01 03 01 15 01 $p22 $p23 $p24 $p25"
bin $(encode $FULL_PLAIN) > full.sav

# Stored stages outside the documented range 1-21, still valid saves
bin $(encode $(set_byte "$VEC_PLAIN" 0 00 4 00 20 00)) > stage0.sav
bin $(encode $(set_byte "$VEC_PLAIN" 0 16 4 16 20 16)) > stage22.sav
bin $(encode $(set_byte "$VEC_PLAIN" 0 02 4 02 20 02)) > stage2.sav

# Invalid saves
bin $(first 25 $VEC_CIPHER) > short.sav
bin $VEC_CIPHER 00 > long.sav
: > empty.sav
bin $(encode $(set_byte "$VEC_PLAIN" 20 02)) > badchk20.sav
bin $(encode $(set_byte "$VEC_PLAIN" 4 00)) > badchk4.sav
bin $(encode $(set_byte "$VEC_PLAIN" 13 0a)) > baddigit.sav
bin $(encode $(set_byte "$VEC_PLAIN" 16 ff)) > baddig16.sav
bin $(encode $(set_byte "$VEC_PLAIN" 18 07)) > badshld.sav

printf 'keep\r\n' > keep.ini
cp v.sav same.sav

# The longest message save_check builds: three-digit check bytes
bin $(encode $(set_byte "$VEC_PLAIN" 0 ff 4 fe 20 fd)) > badchk3.sav

# Existing OUTPUT files, to be replaced or kept, and names silphsav must
# not use for its temporary files
printf 'old\r\n' > repl.ini
mkdir sub
printf 'tmp0' > sub/SILPH000.TMP
printf 'tmp1' > sub/SILPH001.TMP
printf 'old\r\n' > sub/repl.ini
printf 'old\r\n' > ro.ini

# A full floppy disk holding keep.ini: a file can be created on it, but
# nothing written to one
mformat -C -f 360 -i full.img :: || exit 2
mcopy -i full.img keep.ini ::KEEP.INI || exit 2
free=$(mdir -i full.img :: | sed -n 's/ bytes free$//p' | tr -dc 0-9)
head -c "${free:?}" /dev/zero > fill.bin
mcopy -i full.img fill.bin ::FILL.BIN || exit 2
rm fill.bin
[ "$(mdir -i full.img :: | sed -n 's/ bytes free$//p' | tr -dc 0-9)" = 0 ] ||
    exit 2

cat > rc.bat <<'EOS'
@echo off
if errorlevel 2 goto rc2
if errorlevel 1 goto rc1
echo rc0 >c:\r%1.txt
goto end
:rc1
echo rc1 >c:\r%1.txt
goto end
:rc2
echo rc2 >c:\r%1.txt
:end
EOS

cat > steps.bat <<'EOS'
@echo off
rem --- help and version
silphsav --help >o1.txt
call rc 1
silphsav -h >o2.txt
call rc 2
silphsav -? >o3.txt
call rc 3
silphsav --version >o4.txt
call rc 4
rem --- usage errors
err2out silphsav.com >o5.txt
call rc 5
err2out silphsav.com --bogus >o6.txt
call rc 6
err2out silphsav.com -d v.sav o.ini extra >o7.txt
call rc 7
silphsav >o8.txt
call rc 8
rem --- decode the shipped save, each way of naming input and output
silphsav -d v.sav >o10.txt
call rc 10
silphsav -d <v.sav >o11.txt
call rc 11
silphsav -d v.sav out12.ini >o12.txt
call rc 12
silphsav -d - - <v.sav >o13.txt
call rc 13
silphsav -d - out14.ini <v.sav >o14.txt
call rc 14
err2out silphsav.com -d v.sav >o15.txt
call rc 15
silphsav -d -- v.sav >o16.txt
call rc 16
rem --- other valid saves
silphsav -d full.sav >o20.txt
call rc 20
silphsav -d <full.sav >o21.txt
call rc 21
silphsav -d stage0.sav >o22.txt
call rc 22
silphsav -d stage22.sav >o23.txt
call rc 23
silphsav -d stage2.sav >o24.txt
call rc 24
rem --- invalid saves: a message on standard error, nothing on output
err2out silphsav.com -d short.sav >o30.txt
call rc 30
err2out silphsav.com -d long.sav >o31.txt
call rc 31
err2out silphsav.com -d empty.sav >o32.txt
call rc 32
err2out silphsav.com -d badchk20.sav >o33.txt
call rc 33
err2out silphsav.com -d badchk4.sav >o34.txt
call rc 34
err2out silphsav.com -d baddigit.sav >o35.txt
call rc 35
err2out silphsav.com -d baddig16.sav >o36.txt
call rc 36
err2out silphsav.com -d badshld.sav >o37.txt
call rc 37
err2out silphsav.com -d nofile.sav >o38.txt
call rc 38
err2out silphsav.com -d <short.sav >o39.txt
call rc 39
silphsav -d badchk20.sav >o40.txt
call rc 40
rem --- OUTPUT is not created or changed when INPUT is invalid
silphsav -d short.sav new41.ini >o41.txt
call rc 41
silphsav -d badchk20.sav keep.ini >o42.txt
call rc 42
rem --- INPUT and OUTPUT the same file
err2out silphsav.com -d same.sav same.sav >o43.txt
call rc 43
err2out silphsav.com -d same.sav c:\SAME.SAV >o44.txt
call rc 44
rem --- a save is not read from the console
err2out silphsav.com -d >o45.txt
call rc 45
rem --- the longest check-byte message
err2out silphsav.com -d badchk3.sav >o140.txt
call rc 140
rem --- OUTPUT is replaced only once the new file is written
silphsav -d v.sav repl.ini >o141.txt
call rc 141
silphsav -d v.sav sub\repl.ini >o142.txt
call rc 142
attrib +r ro.ini
err2out silphsav.com -d v.sav ro.ini >o143.txt
call rc 143
attrib -r ro.ini
err2out silphsav.com -d v.sav sub >o144.txt
call rc 144
silphsav -d v.sav nul >o145.txt
call rc 145
imgmount a full.img -t floppy >nul
err2out silphsav.com -d v.sav a:keep.ini >o146.txt
call rc 146
err2out silphsav.com -d v.sav a:new.ini >o147.txt
call rc 147
imgmount -u a >nul
EOS

SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout 300 \
    "$DOSBOX" -defaultconf -silent -nogui -nomenu \
    -set "cpu cycles=max" \
    -c "mount c \"$work\"" -c "c:" \
    -c "steps.bat" -c "exit" >dosbox.log 2>&1

# ------------------------------------------------------------------
# checks

# rc STEP EXPECTED-STATUS
rc() {
    got=$(tr -d ' \r' < "R$1.TXT" 2>/dev/null | sed 's/^rc//')
    if [ "$got" = "$2" ]; then
        ok
    else
        not_ok "step $1: exit status ${got:-missing}, expected $2"
    fi
}

# expect STEP < expected-lines; compares ON.TXT with CRs removed
expect() {
    tr -d '\r' < "O$1.TXT" 2>/dev/null > got.txt
    cat > want.txt
    if cmp -s got.txt want.txt; then
        ok
    else
        not_ok "step $1: output differs"
        diff want.txt got.txt | sed 's/^/    /'
    fi
}

# same NAME FILE WANT-FILE: byte for byte
same() {
    if cmp -s "$2" "$3"; then
        ok
    else
        not_ok "$1: $2 differs from $3"
        cmp "$2" "$3" 2>&1 | sed 's/^/    /'
    fi
}

# has STEP LINE: ON.TXT has the line LINE (CRs removed)
has() {
    if tr -d '\r' < "O$1.TXT" | grep -qxF "$2"; then
        ok
    else
        not_ok "step $1: no line '$2'"
    fi
}

# help and version
rc 1 0
check "step 1: help" grep -q '^Usage: silphsav -d' O1.TXT
rc 2 0
check "step 2: -h same as --help" cmp -s O1.TXT O2.TXT
rc 3 0
check "step 3: -? same as --help" cmp -s O1.TXT O3.TXT
rc 4 0
expect 4 <<EOS
silphsav $(cat "$top/VERSION")
EOS

# usage errors
rc 5 1
expect 5 <<'EOS'
silphsav: no operation given (-d)
Try 'silphsav --help' for more information.
EOS
rc 6 1
expect 6 <<'EOS'
silphsav: unrecognized option '--bogus'
Try 'silphsav --help' for more information.
EOS
rc 7 1
expect 7 <<'EOS'
silphsav: extra operand 'extra'
Try 'silphsav --help' for more information.
EOS
rc 8 1
expect 8 < /dev/null

# decoding the shipped save: the INI exactly, with CR LF line ends,
# whichever way input and output are named
rc 10 0
same "step 10" O10.TXT default.crl
rc 11 0
same "step 11: standard input" O11.TXT default.crl
rc 12 0
expect 12 < /dev/null
same "step 12: OUTPUT file" OUT12.INI default.crl
rc 13 0
same "step 13: - -" O13.TXT default.crl
rc 14 0
expect 14 < /dev/null
same "step 14: - OUTPUT" OUT14.INI default.crl
rc 15 0
same "step 15: nothing on standard error" O15.TXT default.crl
rc 16 0
same "step 16: --" O16.TXT default.crl

# a save with every independent byte set, and control bytes in its
# encoded form (also read from standard input)
rc 20 0
for line in \
    'stored_stage = 21' \
    'weapon_1 = 0x3A' \
    'weapon_2 = 0xC5' \
    'counter_a = 2' \
    'equip_level = 4' \
    'equip_slot_1 = 1' \
    'equip_slot_2 = 2' \
    'counter_b = 15' \
    'equip_value_1 = 4' \
    'equip_value_2 = 3' \
    'score = 987654' \
    'icon4_flag = 1' \
    'shield = 3' \
    'icon5_flag = 1' \
    'icon3_flag = 1' \
    "damage_flags = 0x$(echo $p22 | tr a-f A-F)" \
    "counter_c = $((0x$p23))" \
    "transient = $((0x$p24))" \
    "padding = $((0x$p25))" \
    '; This value loads as in-memory 20.'
do
    has 20 "$line"
done
check "step 20: no range note" sh -c '! grep -q "outside the documented" O20.TXT'
rc 21 0
same "step 21: binary standard input" O21.TXT O20.TXT

# stored stage: in-memory value and the range note
rc 22 0
has 22 'stored_stage = 0'
has 22 '; This value loads as in-memory 255.'
has 22 '; It is outside the documented range 1-21.'
rc 23 0
has 23 'stored_stage = 22'
has 23 '; This value loads as in-memory 21.'
has 23 '; It is outside the documented range 1-21.'
rc 24 0
has 24 'stored_stage = 2'
has 24 '; This value loads as in-memory 1.'

# invalid saves
rc 30 1
expect 30 <<'EOS'
silphsav: short.sav: fewer than 26 bytes; a Silpheed save file is exactly 26
EOS
rc 31 1
expect 31 <<'EOS'
silphsav: long.sav: more than 26 bytes; a Silpheed save file is exactly 26
EOS
rc 32 1
expect 32 <<'EOS'
silphsav: empty.sav: fewer than 26 bytes; a Silpheed save file is exactly 26
EOS
rc 33 1
expect 33 <<'EOS'
silphsav: badchk20.sav: check bytes differ (byte 0 = 1, byte 4 = 1, byte 20 = 2); the game would ignore this file
EOS
rc 34 1
expect 34 <<'EOS'
silphsav: badchk4.sav: check bytes differ (byte 0 = 1, byte 4 = 0, byte 20 = 1); the game would ignore this file
EOS
rc 35 1
expect 35 <<'EOS'
silphsav: baddigit.sav: score digit in byte 13 is 10, not 0-9
EOS
rc 36 1
expect 36 <<'EOS'
silphsav: baddig16.sav: score digit in byte 16 is 255, not 0-9
EOS
rc 37 1
expect 37 <<'EOS'
silphsav: badshld.sav: shield (byte 18) is 7, not 0-6
EOS
rc 38 1
check "step 38: missing file" grep -q '^silphsav: nofile.sav: cannot open' O38.TXT
rc 39 1
expect 39 <<'EOS'
silphsav: standard input: fewer than 26 bytes; a Silpheed save file is exactly 26
EOS
rc 40 1
expect 40 < /dev/null

# OUTPUT untouched
rc 41 1
check "step 41: OUTPUT not created" sh -c '[ ! -e NEW41.INI ] && [ ! -e new41.ini ]'
rc 42 1
check "step 42: OUTPUT not changed" [ "$(cat keep.ini)" = "$(printf 'keep\r')" ]

# same file
rc 43 1
expect 43 <<'EOS'
silphsav: same.sav: is the same file as INPUT; write to another file
EOS
rc 44 1
expect 44 <<'EOS'
silphsav: c:\SAME.SAV: is the same file as INPUT; write to another file
EOS
same "steps 43-44: INPUT unchanged" same.sav v.sav

# console
rc 45 1
check "step 45: console refused" grep -q 'refusing to read a save file from the console' O45.TXT

# the longest message save_check builds (95 characters), whole
rc 140 1
expect 140 <<'EOS'
silphsav: badchk3.sav: check bytes differ (byte 0 = 255, byte 4 = 254, byte 20 = 253); the game would ignore this file
EOS

# files in directory DIR whose names match the extended regexp RE, any case
named() { ls "$1" | grep -iEx "$2"; }

# replacing an existing OUTPUT: the new file in its place, the old one
# and the temporary file gone, other files untouched
rc 141 0
expect 141 < /dev/null
check "step 141: one repl.ini" [ "$(named . 'repl\.ini' | wc -l)" -eq 1 ]
same "step 141: replaced" "$(named . 'repl\.ini')" default.crl
rc 142 0
expect 142 < /dev/null
check "step 142: files in sub" [ "$(ls sub | wc -l)" -eq 3 ]
same "step 142: replaced" "sub/$(named sub 'repl\.ini')" default.crl
check "step 142: SILPH000.TMP kept" [ "$(cat sub/SILPH000.TMP)" = tmp0 ]
check "step 142: SILPH001.TMP kept" [ "$(cat sub/SILPH001.TMP)" = tmp1 ]

# OUTPUT that cannot be written: read-only, a directory
rc 143 1
check "step 143: message" grep -q '^silphsav: ro\.ini: cannot create: ' O143.TXT
check "step 143: OUTPUT not changed" [ "$(cat ro.ini)" = "$(printf 'old\r')" ]
rc 144 1
check "step 144: message" grep -q '^silphsav: sub: cannot create: ' O144.TXT

# a device is written directly
rc 145 0
expect 145 < /dev/null
check "step 145: no file NUL" [ -z "$(named . 'nul(\..*)?')" ]

# a full disk: the write fails, and the old file is kept, no new or
# temporary file left
rc 146 1
check "step 146: message" grep -q '^silphsav: a:keep\.ini: write error: ' O146.TXT
check "step 146: OUTPUT not changed" \
    [ "$(mtype -i full.img ::KEEP.INI)" = "$(printf 'keep\r')" ]
rc 147 1
check "step 147: message" grep -q '^silphsav: a:new\.ini: write error: ' O147.TXT
check "steps 146-147: no other files on the disk" \
    [ "$(mdir -b -i full.img :: | sort | tr '\n' ' ')" = '::/FILL.BIN ::/KEEP.INI ' ]

check "no temporary files left" [ -z "$(named . 'silph[0-9]+\.tmp')" ]

# ------------------------------------------------------------------

echo "$pass passed, $fail failed"
if [ "$fail" -ne 0 ] || [ "${KEEP:-0}" = 1 ]; then
    echo "work directory: $work"
else
    rm -rf "$work"
fi
[ "$fail" -eq 0 ]
