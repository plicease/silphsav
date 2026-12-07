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
#              directory, CPUTYPE to set DOSBox-X's cputype (make
#              test-8086 sets 8086; the default is DOSBox-X's, a 386 or
#              later). Step 0 checks that the CPU is an 8086 exactly when
#              CPUTYPE says so.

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

# CPU86.COM: exit status 1 on an 8086/8088, 0 on a later CPU. An 8086
# always reads FLAGS bits 12-15 as 1; later CPUs in real mode read them
# as 0 here.
#   pushf / pop ax / and ax,0F000h / cmp ax,0F000h / mov ax,4C00h /
#   jne +2 / mov al,1 / int 21h
printf '\234\130\045\000\360\075\000\360\270\000\114\165\002\260\001\315\041' \
    > CPU86.COM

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
# --- INI fixtures for -e, made from tests/default.ini (LF line ends)

ini=$top/tests/default.ini
ini_lines=$(wc -l < "$ini")
# ini_set KEY VALUE: default.ini with KEY's value replaced
ini_set() { sed "s/^$1 = .*/$1 = $2/" "$ini"; }
# ini_del KEY: default.ini without KEY's line
ini_del() { grep -v "^$1 = " "$ini"; }
# lineof KEY: KEY's line number in default.ini
lineof() { grep -n "^$1 = " "$ini" | cut -d: -f1; }

cp "$ini" e_lf.ini
cp default.crl e_crlf.ini
{ cat default.crl; printf '\032garbage after ^Z\r\n'; } > e_ctlz.ini
printf '%s' "$(cat "$ini")" > e_nonl.ini

# Hand edited: other order, case, blanks and tabs, hex, leading zeros,
# whole-line and trailing comments
{
    echo '# my edited save'
    echo '  [ Save ]'
    echo 'padding = 0xAB'
    echo 'FORMAT=1'
    printf 'stored_stage\t=\t0x05   ; loads as in-memory 4\n'
    echo 'weapon_1 = 0x0f'
    echo 'weapon_2 = 255'
    echo 'counter_a = 000'
    echo 'Equip_Level = 0X3'
    echo 'equip_slot_1 = 1'
    echo 'equip_slot_2 = 2'
    echo 'counter_b = 0'
    echo '   ; an indented comment'
    echo 'equip_value_1 = 4'
    echo 'equip_value_2 = 4'
    echo 'score = 120340  # a comment'
    echo 'icon4_flag = 0'
    echo 'shield = 0'
    echo 'icon5_flag = 0xff'
    echo 'icon3_flag = 0'
    echo 'damage_flags = 0x07'
    echo ''
    echo 'counter_c = 9'
    echo 'transient = 0xFF'
} > e_edit.ini
EDIT_PLAIN="05 0f ff 00 05 03 01 02 00 04 04 00 04 03 00 02 01 00 00 ff 05 00 07 09 ff ab"

# Boundaries
{ ini_set score 999999 | sed 's/^shield = .*/shield = 6/; s/^stored_stage = .*/stored_stage = 21/'; } > e_max.ini
{ ini_set score 0 | sed 's/^shield = .*/shield = 0/; s/^weapon_1 = .*/weapon_1 = 0/; s/^weapon_2 = .*/weapon_2 = 0x00/'; } > e_min.ini
ini_set stored_stage 0 > e_st0.ini
ini_set stored_stage 22 > e_st22.ini
ini_set stored_stage 255 > e_st255.ini
MAX_PLAIN=$(set_byte "$VEC_PLAIN" 0 15 4 15 20 15 11 09 12 09 13 09 14 09 15 09 16 09)
MIN_PLAIN=$(set_byte "$VEC_PLAIN" 1 00 2 00 18 00)

# Generated valid saves, for round trips: random bytes, then the rules
for seed in 1 2 3 4 5 6; do
    bin $(encode $(awk -v seed=$seed 'BEGIN {
        srand(seed)
        for (i = 0; i < 26; i++) b[i] = int(rand() * 256)
        b[4] = b[20] = b[0]
        for (i = 11; i <= 16; i++) b[i] = int(rand() * 10)
        b[18] = int(rand() * 7)
        for (i = 0; i < 26; i++) printf "%s%02x", (i ? " " : ""), b[i]
        print ""
    }')) > rnd$seed.sav
done

# Invalid INI
ini_del padding > x_miss.ini
ini_del format > x_nofmt.ini
{ cat "$ini"; echo 'score = 5'; } > x_dup.ini
{ cat "$ini"; echo 'bogus = 1'; } > x_unk.ini
ini_set counter_b abc > x_abc.ini
ini_set counter_b -1 > x_neg.ini
ini_set counter_b '' > x_empty.ini
ini_set counter_b 0x > x_0x.ini
ini_set counter_b '1 2' > x_two.ini
# The longest message encode_ini builds: a value cut at 40 characters
ini_set equip_value_1 $(printf '%050d' 0 | tr 0 x) > x_longv.ini
ini_set weapon_1 256 > x_256.ini
ini_set weapon_1 0x100 > x_x100.ini
ini_set score 1000000 > x_score.ini
# Numbers too large for 32 bits, made larger by trailing zeros: out of
# range, not wrapped to a value in range (2^32 * 10 and 2^32 * 16 wrap
# to 0)
ini_set score 42949672960 > x_ovf10.ini
ini_set weapon_1 0x1000000000 > x_ovf16.ini
ini_set weapon_1 99999999999999999999999999990 > x_ovfl.ini
# Format versions: the largest 32-bit number, and one larger
ini_set format 4294967295 > x_fmtmax.ini
ini_set format 42949672960 > x_fmtbig.ini
ini_set format 0x100000000 > x_fmtbigx.ini
# Comments right after a value, no blank between
sed 's/^score = .*/score = 120340;best/; s/^weapon_1 = .*/weapon_1 = 0x3A#hex/; s/^padding = .*/padding = 7;/' "$ini" > e_cmt.ini
bin $(encode $(set_byte "$VEC_PLAIN" 1 3a 11 00 12 04 13 03 14 00 15 02 16 01 25 07)) > cmt.sav
ini_set shield 7 > x_shld.ini
ini_set padding 99999999999999999999 > x_huge.ini
{ ini_set format 2; echo 'new_key = 1'; } > x_fmt2.ini
{ echo 'score = 1'; cat "$ini"; } > x_before.ini
{ cat "$ini"; echo '[other]'; } > x_sect.ini
{ cat "$ini"; echo '[save]'; } > x_two_s.ini
{ cat "$ini"; echo 'hello'; } > x_noeq.ini
{ cat "$ini"; printf 'x = \001\n'; } > x_ctl.ini
{ cat "$ini"; printf '; caf\351\n'; } > x_8bit.ini
{ cat "$ini"; printf ';%0300d\n' 0; } > x_long.ini
{ cat "$ini"; printf 'score = 1\r2\n'; } > x_cr.ini
: > x_none.ini
{ cat "$ini"; awk 'BEGIN { for (i = 0; i < 200; i++) printf ";%059d\n", 0 }'; } > x_big.ini
cp "$ini" same.ini
printf 'keep\r\n' > keep.sav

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
rem --- the CPU the steps run on
cpu86
call rc 0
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
rem --- encode the shipped save's INI, each way of naming input and output
silphsav -e e_lf.ini o50.sav >o50.txt
call rc 50
silphsav -e e_crlf.ini o51.sav >o51.txt
call rc 51
silphsav -e e_ctlz.ini o52.sav >o52.txt
call rc 52
silphsav -e e_nonl.ini o53.sav >o53.txt
call rc 53
silphsav -e <e_crlf.ini >o54.sav
call rc 54
silphsav -e - - <e_lf.ini >o55.sav
call rc 55
err2out silphsav.com -e e_lf.ini o56.sav >o56.txt
call rc 56
rem --- edited values and boundaries
silphsav -e e_edit.ini o60.sav >o60.txt
call rc 60
silphsav -e e_max.ini o61.sav >o61.txt
call rc 61
silphsav -e e_min.ini o62.sav >o62.txt
call rc 62
err2out silphsav.com -e e_st0.ini o63.sav >o63.txt
call rc 63
err2out silphsav.com -e e_st22.ini o64.sav >o64.txt
call rc 64
err2out silphsav.com -e e_st255.ini o65.sav >o65.txt
call rc 65
rem --- round trips: decode, encode, compare
silphsav -e o20.txt o70.sav
call rc 70
silphsav -e <o20.txt >o71.sav
call rc 71
silphsav -e o22.txt o72.sav
call rc 72
silphsav -e o23.txt o73.sav
call rc 73
silphsav -e o24.txt o74.sav
call rc 74
silphsav -d full.sav | silphsav -e >o75.sav
call rc 75
silphsav -d rnd1.sav rnd1.ini
silphsav -e rnd1.ini o76.sav
call rc 76
silphsav -d rnd2.sav rnd2.ini
silphsav -e rnd2.ini o77.sav
call rc 77
silphsav -d rnd3.sav rnd3.ini
silphsav -e rnd3.ini o78.sav
call rc 78
silphsav -d rnd4.sav rnd4.ini
silphsav -e rnd4.ini o79.sav
call rc 79
silphsav -d rnd5.sav rnd5.ini
silphsav -e rnd5.ini o80.sav
call rc 80
silphsav -d rnd6.sav rnd6.ini
silphsav -e rnd6.ini o81.sav
call rc 81
rem --- invalid INI: a message, no OUTPUT
err2out silphsav.com -e x_miss.ini o100.sav >o100.txt
call rc 100
err2out silphsav.com -e x_nofmt.ini o101.sav >o101.txt
call rc 101
err2out silphsav.com -e x_dup.ini o102.sav >o102.txt
call rc 102
err2out silphsav.com -e x_unk.ini o103.sav >o103.txt
call rc 103
err2out silphsav.com -e x_abc.ini o104.sav >o104.txt
call rc 104
err2out silphsav.com -e x_neg.ini o105.sav >o105.txt
call rc 105
err2out silphsav.com -e x_empty.ini o106.sav >o106.txt
call rc 106
err2out silphsav.com -e x_0x.ini o107.sav >o107.txt
call rc 107
err2out silphsav.com -e x_two.ini o108.sav >o108.txt
call rc 108
err2out silphsav.com -e x_256.ini o109.sav >o109.txt
call rc 109
err2out silphsav.com -e x_x100.ini o110.sav >o110.txt
call rc 110
err2out silphsav.com -e x_score.ini o111.sav >o111.txt
call rc 111
err2out silphsav.com -e x_shld.ini o112.sav >o112.txt
call rc 112
err2out silphsav.com -e x_huge.ini o113.sav >o113.txt
call rc 113
err2out silphsav.com -e x_fmt2.ini o114.sav >o114.txt
call rc 114
err2out silphsav.com -e x_before.ini o115.sav >o115.txt
call rc 115
err2out silphsav.com -e x_sect.ini o116.sav >o116.txt
call rc 116
err2out silphsav.com -e x_two_s.ini o117.sav >o117.txt
call rc 117
err2out silphsav.com -e x_noeq.ini o118.sav >o118.txt
call rc 118
err2out silphsav.com -e x_ctl.ini o119.sav >o119.txt
call rc 119
err2out silphsav.com -e x_8bit.ini o120.sav >o120.txt
call rc 120
err2out silphsav.com -e x_long.ini o121.sav >o121.txt
call rc 121
err2out silphsav.com -e x_cr.ini o122.sav >o122.txt
call rc 122
err2out silphsav.com -e x_none.ini o123.sav >o123.txt
call rc 123
err2out silphsav.com -e x_big.ini o124.sav >o124.txt
call rc 124
err2out silphsav.com -e <x_dup.ini >o125.txt
call rc 125
silphsav -e x_dup.ini keep.sav >o126.txt
call rc 126
rem --- other errors
err2out silphsav.com -e same.ini SAME.INI >o130.txt
call rc 130
err2out silphsav.com -d -e v.sav >o131.txt
call rc 131
silphsav -e e_lf.ini
call rc 132
err2out silphsav.com -e x_longv.ini o133.sav >o133.txt
call rc 133
rem --- numbers too large for 32 bits; comments right after a value
err2out silphsav.com -e x_ovf10.ini o134.sav >o134.txt
call rc 134
err2out silphsav.com -e x_ovf16.ini o135.sav >o135.txt
call rc 135
err2out silphsav.com -e x_ovfl.ini o136.sav >o136.txt
call rc 136
err2out silphsav.com -e x_fmtmax.ini o137.sav >o137.txt
call rc 137
err2out silphsav.com -e x_fmtbig.ini o138.sav >o138.txt
call rc 138
err2out silphsav.com -e x_fmtbigx.ini o139.sav >o139.txt
call rc 139
silphsav -e e_cmt.ini o150.sav >o150.txt
call rc 150
EOS

SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy timeout -k 10 300 \
    "$DOSBOX" -defaultconf -silent -nogui -nomenu \
    -set "cpu cycles=max" ${CPUTYPE:+-set "cpu cputype=$CPUTYPE"} \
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

# the CPU: an 8086 exactly when CPUTYPE asks for one
case ${CPUTYPE:-} in
8086*|8088*) rc 0 1; cpu="an 8086" ;;
*)           rc 0 0; cpu="DOSBox-X's ${CPUTYPE:-default} CPU, not an 8086" ;;
esac

# help and version
rc 1 0
check "step 1: help" grep -q '^Usage: silphsav -d' O1.TXT
check "step 1: help mentions -e" grep -q '^  -e ' O1.TXT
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
silphsav: no operation given (-d or -e)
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

# encoding the shipped save's INI
for n in 50 51 52 53; do
    rc $n 0
    expect $n < /dev/null
    same "step $n" O$n.SAV v.sav
done
rc 54 0
same "step 54: standard input and output" O54.SAV v.sav
rc 55 0
same "step 55: - -" O55.SAV v.sav
rc 56 0
expect 56 < /dev/null
same "step 56: nothing on standard error" O56.SAV v.sav

# edited values and boundaries
bin $(encode $EDIT_PLAIN) > want60.sav
rc 60 0
same "step 60: edited INI" O60.SAV want60.sav
bin $(encode $MAX_PLAIN) > want61.sav
rc 61 0
expect 61 < /dev/null
same "step 61: maximum values" O61.SAV want61.sav
bin $(encode $MIN_PLAIN) > want62.sav
rc 62 0
same "step 62: minimum values" O62.SAV want62.sav
rc 63 0
expect 63 <<'EOS'
silphsav: e_st0.ini: warning: stored_stage 0 is outside the documented range 1-21
EOS
same "step 63: stored stage 0" O63.SAV stage0.sav
rc 64 0
expect 64 <<'EOS'
silphsav: e_st22.ini: warning: stored_stage 22 is outside the documented range 1-21
EOS
same "step 64: stored stage 22" O64.SAV stage22.sav
rc 65 0
bin $(encode $(set_byte "$VEC_PLAIN" 0 ff 4 ff 20 ff)) > want65.sav
same "step 65: stored stage 255" O65.SAV want65.sav

# round trips, byte for byte
rc 70 0
same "step 70: full.sav" O70.SAV full.sav
rc 71 0
same "step 71: full.sav through standard input and output" O71.SAV full.sav
rc 72 0
same "step 72: stage0.sav" O72.SAV stage0.sav
rc 73 0
same "step 73: stage22.sav" O73.SAV stage22.sav
rc 74 0
same "step 74: stage2.sav" O74.SAV stage2.sav
rc 75 0
same "step 75: through a pipe" O75.SAV full.sav
for seed in 1 2 3 4 5 6; do
    n=$((75 + seed))
    rc $n 0
    same "step $n: rnd$seed.sav" O$n.SAV rnd$seed.sav
done

# invalid INI
# bad STEP < expected message: status 1, the message, no OUTPUT
bad() {
    rc $1 1
    expect $1
    check "step $1: OUTPUT not created" sh -c "[ ! -e O$1.SAV ] && [ ! -e o$1.sav ]"
}
last=$((ini_lines + 1))
bad 100 <<'EOS'
silphsav: x_miss.ini: missing key 'padding'
EOS
bad 101 <<'EOS'
silphsav: x_nofmt.ini: missing key 'format'
EOS
bad 102 <<EOS
silphsav: x_dup.ini:$last: duplicate key 'score' (first on line $(lineof score))
EOS
bad 103 <<EOS
silphsav: x_unk.ini:$last: unknown key 'bogus'
EOS
l=$(lineof counter_b)
bad 104 <<EOS
silphsav: x_abc.ini:$l: malformed value 'abc' for 'counter_b'; expected a decimal number or 0x and hex digits
EOS
bad 105 <<EOS
silphsav: x_neg.ini:$l: malformed value '-1' for 'counter_b'; expected a decimal number or 0x and hex digits
EOS
bad 106 <<EOS
silphsav: x_empty.ini:$l: malformed value '' for 'counter_b'; expected a decimal number or 0x and hex digits
EOS
bad 107 <<EOS
silphsav: x_0x.ini:$l: malformed value '0x' for 'counter_b'; expected a decimal number or 0x and hex digits
EOS
bad 108 <<EOS
silphsav: x_two.ini:$l: malformed value '1 2' for 'counter_b'; expected a decimal number or 0x and hex digits
EOS
bad 109 <<EOS
silphsav: x_256.ini:$(lineof weapon_1): value '256' for 'weapon_1' is out of range 0-255
EOS
bad 110 <<EOS
silphsav: x_x100.ini:$(lineof weapon_1): value '0x100' for 'weapon_1' is out of range 0-255
EOS
bad 111 <<EOS
silphsav: x_score.ini:$(lineof score): value '1000000' for 'score' is out of range 0-999999
EOS
bad 112 <<EOS
silphsav: x_shld.ini:$(lineof shield): value '7' for 'shield' is out of range 0-6
EOS
bad 113 <<EOS
silphsav: x_huge.ini:$(lineof padding): value '99999999999999999999' for 'padding' is out of range 0-255
EOS
bad 114 <<EOS
silphsav: x_fmt2.ini:$(lineof format): unsupported INI format version 2; silphsav reads format 1
EOS
bad 115 <<'EOS'
silphsav: x_before.ini:1: key before the [save] section
EOS
bad 116 <<EOS
silphsav: x_sect.ini:$last: unknown section 'other'; only [save] is allowed
EOS
bad 117 <<EOS
silphsav: x_two_s.ini:$last: second [save] section
EOS
bad 118 <<EOS
silphsav: x_noeq.ini:$last: expected KEY = VALUE, a comment or [save]
EOS
bad 119 <<EOS
silphsav: x_ctl.ini:$last: not an ASCII text character (code 1)
EOS
bad 120 <<EOS
silphsav: x_8bit.ini:$last: not an ASCII text character (code 233)
EOS
bad 121 <<EOS
silphsav: x_long.ini:$last: line longer than 255 characters
EOS
bad 122 <<EOS
silphsav: x_cr.ini:$last: carriage return inside a line
EOS
bad 123 <<'EOS'
silphsav: x_none.ini: no [save] section
EOS
bad 124 <<'EOS'
silphsav: x_big.ini: larger than 8192 bytes; not a silphsav INI
EOS
rc 125 1
expect 125 <<EOS
silphsav: standard input:$last: duplicate key 'score' (first on line $(lineof score))
EOS
rc 126 1
expect 126 < /dev/null
check "step 126: OUTPUT not changed" [ "$(cat keep.sav)" = "$(printf 'keep\r')" ]

# other errors
rc 130 1
expect 130 <<'EOS'
silphsav: SAME.INI: is the same file as INPUT; write to another file
EOS
same "step 130: INPUT unchanged" same.ini "$ini"
rc 131 1
expect 131 <<'EOS'
silphsav: only one of -d and -e may be given
Try 'silphsav --help' for more information.
EOS
rc 132 1

# the longest message encode_ini builds (126 characters), whole
bad 133 <<EOS
silphsav: x_longv.ini:$(lineof equip_value_1): malformed value 'xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx...' for 'equip_value_1'; expected a decimal number or 0x and hex digits
EOS

# numbers too large for 32 bits are out of range, not wrapped
bad 134 <<EOS
silphsav: x_ovf10.ini:$(lineof score): value '42949672960' for 'score' is out of range 0-999999
EOS
bad 135 <<EOS
silphsav: x_ovf16.ini:$(lineof weapon_1): value '0x1000000000' for 'weapon_1' is out of range 0-255
EOS
bad 136 <<EOS
silphsav: x_ovfl.ini:$(lineof weapon_1): value '99999999999999999999999999990' for 'weapon_1' is out of range 0-255
EOS
# a format version too large is told apart from a representable one
bad 137 <<EOS
silphsav: x_fmtmax.ini:$(lineof format): unsupported INI format version 4294967295; silphsav reads format 1
EOS
bad 138 <<EOS
silphsav: x_fmtbig.ini:$(lineof format): unsupported INI format version larger than 4294967295; silphsav reads format 1
EOS
bad 139 <<EOS
silphsav: x_fmtbigx.ini:$(lineof format): unsupported INI format version larger than 4294967295; silphsav reads format 1
EOS

# a comment right after a value
rc 150 0
expect 150 < /dev/null
same "step 150: comment after a value" O150.SAV cmt.sav

check "no temporary files left" [ -z "$(named . 'silph[0-9]+\.tmp')" ]

# ------------------------------------------------------------------

echo "$pass passed, $fail failed (on $cpu)"
if [ "$fail" -ne 0 ] || [ "${KEEP:-0}" = 1 ]; then
    echo "work directory: $work"
else
    rm -rf "$work"
fi
[ "$fail" -eq 0 ]
