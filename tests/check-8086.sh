#!/bin/sh
#
# Test scripts/check-8086 itself: it must reject each 80186-and-later
# instruction in tests/cpu186.asm, whether the module is an object file
# or a library member, and accept tests/cpu8086.asm. (make check-8086
# runs it on SILPHSAV.COM's map.)
#
# Usage: tests/check-8086.sh   (with WATCOM set: . build/tools.env)

set -u

top=$(cd "$(dirname "$0")/.." && pwd)
: "${WATCOM:?WATCOM is not set (source build/tools.env)}"
check=$top/scripts/check-8086

work=$(mktemp -d "${TMPDIR:-/tmp}/check-8086-test.XXXXXX") || exit 2
trap 'rm -rf "$work"' EXIT
cd "$work" || exit 2

pass=0
fail=0
ok()     { pass=$((pass + 1)); }
not_ok() { echo "FAIL: $*"; fail=$((fail + 1)); }

"$WATCOM/binl64/wasm" -q -fo=bad.obj "$top/tests/cpu186.asm" || exit 2
"$WATCOM/binl64/wasm" -q -fo=good.obj "$top/tests/cpu8086.asm" || exit 2
"$WATCOM/binl64/wlib" -q -n BAD.LIB +bad.obj >/dev/null || exit 2

# What check-8086 prints, blanks squeezed
run() {
    "$check" "$1" > out.txt 2> err.txt
    echo $? > rc.txt
    tr -s '\t ' '  ' < out.txt > got.txt
}

# expect NAME STATUS < expected-lines
expect() {
    cat > want.txt
    if [ "$(cat rc.txt)" = "$2" ] && cmp -s got.txt want.txt; then
        ok
    else
        not_ok "$1 (exit status $(cat rc.txt), expected $2)"
        diff want.txt got.txt | sed 's/^/    /'
        sed 's/^/    stderr: /' err.txt
    fi
}

findings() {
    sed "s|^|$1: |" <<'EOS'
push 1234H (immediate push)
pusha (not an 8086 instruction)
popa (not an 8086 instruction)
enter 4,0 (not an 8086 instruction)
leave (not an 8086 instruction)
shl ax,3 (shift count other than 1 or cl)
imul ax,bx,3 (multi-operand imul)
mov eax,ebx (register not on the 8086)
mov ax,fs (register not on the 8086)
movzx ax,bl (not an 8086 instruction)
EOS
}

echo 'Module: bad.obj(bad.obj)' > bad.map
run bad.map
findings bad.obj > want.lst
expect "an object with 186 and 386 instructions" 1 < want.lst

# A member is named after its source file, as in the map: wlib -x
# extracts it as cpu186.o
echo 'Module: BAD.LIB(/somewhere/tests/cpu186.asm)' > lib.map
run lib.map
findings 'BAD.LIB(/somewhere/tests/cpu186.asm)' > want.lst
expect "a library member" 1 < want.lst

echo 'Module: good.obj(good.obj)' > good.map
run good.map
expect "an object with 8086 instructions only" 0 <<'EOS'
1 modules: 8086 instructions only
EOS

printf 'Module: good.obj(good.obj)\nModule: bad.obj(bad.obj)\n' > both.map
run both.map
findings bad.obj > want.lst
expect "one bad module among good ones" 1 < want.lst

echo 'nothing here' > empty.map
run empty.map
expect "a map with no modules" 2 < /dev/null

echo 'Module: gone.obj(gone.obj)' > gone.map
run gone.map
expect "a missing object" 2 < /dev/null

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
