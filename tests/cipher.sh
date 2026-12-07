# Shell helpers for tests: the Silpheed save cipher, written from
# docs/SILPHEED-SAVE-FORMAT.md section 2 apart from the C code, and
# byte-list utilities. Sourced by tests/run.sh. Byte lists are
# space-separated two-digit hex numbers.

K1="6d 61 72 72 69 65 64 6f 6e 61 70 72 69 6c 32 32 31 39 37 38 77 68 61 74 61 64"
K2="10 00 05 01 30 20 13 10 05 45 50 53 17 33 67 73 92 90 69 63 10 15 33 42 57 62"

# The test vector (the shipped DEFAULT.SAV)
VEC_CIPHER="7c 9e 92 73 98 84 77 7f 73 a6 c0 c5 80 9f 99 a5 c3 c9 9a 9b 86 7d 94 b6 b8 c6"
VEC_PLAIN="01 ff ff 00 01 01 00 00 00 00 00 00 00 00 00 00 00 00 06 00 01 00 00 00 00 00"

# nth N LIST...: the Nth (from 1) item of LIST
nth() {
    shift "$1"
    echo "$1"
}

# encode PLAIN...: the encoded bytes, C = ((P xor K1) + K2) mod 256
encode() {
    _i=1
    _out=
    for _p; do
        _c=$(( ((0x$_p ^ 0x$(nth $_i $K1)) + 0x$(nth $_i $K2)) & 255 ))
        _out="$_out $(printf '%02x' "$_c")"
        _i=$((_i + 1))
    done
    echo $_out
}

# decode CIPHER...: the decoded bytes, P = ((C - K2) mod 256) xor K1
decode() {
    _i=1
    _out=
    for _c; do
        _p=$(( ((0x$_c - 0x$(nth $_i $K2)) & 255) ^ 0x$(nth $_i $K1) ))
        _out="$_out $(printf '%02x' "$_p")"
        _i=$((_i + 1))
    done
    echo $_out
}

# plain_for OFFSET C: the plaintext byte that encodes to C at OFFSET
plain_for() {
    _n=$(($1 + 1))
    printf '%02x\n' $(( ((0x$2 - 0x$(nth $_n $K2)) & 255) ^ 0x$(nth $_n $K1) ))
}

# set_byte "LIST" OFFSET HEX [OFFSET HEX]...: LIST with bytes replaced
set_byte() {
    _list=$1
    shift
    while [ $# -ge 2 ]; do
        _list=$(echo $_list | awk -v o="$1" -v v="$2" '{ $(o + 1) = v; print }')
        shift 2
    done
    echo $_list
}

# first N LIST...: the first N items
first() {
    _n=$1
    shift
    echo "$@" | cut -d' ' -f1-"$_n"
}

# bin HEX...: write the bytes
bin() {
    for _h; do
        printf "\\$(printf '%03o' "0x$_h")"
    done
}
