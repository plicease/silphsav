#!/bin/sh
#
# Check the layout of the release ZIP built by "make dist".
#
# - The entries are exactly the expected ones, under silphsav-VERSION/,
#   with docs/ kept as a directory.
# - Every entry, directories included, has the fixed time 1980-01-01
#   00:00.
# - Every relative link in the packaged README.md names a file in the
#   ZIP.
# - The packaged SILPHSAV.COM is the one that was built.
#
# Usage: tests/dist.sh build/silphsav-VERSION.zip SILPHSAV.COM

set -u

zip=$1
prog=$2
top=$(cd "$(dirname "$0")/.." && pwd)
dir=silphsav-$(cat "$top/VERSION")
pass=0
fail=0
LC_ALL=C
export LC_ALL

ok()     { pass=$((pass + 1)); }
not_ok() { echo "FAIL: $*"; fail=$((fail + 1)); }

[ -f "$zip" ] || { echo "$zip not found" >&2; exit 2; }
work=$(mktemp -d "${TMPDIR:-/tmp}/silphdist.XXXXXX")
trap 'rm -rf "$work"' EXIT

# entries
zipinfo -1 "$zip" > "$work/got"
cat > "$work/want" <<EOS
$dir/
$dir/LICENSE
$dir/README.md
$dir/SILPHSAV.COM
$dir/docs/
$dir/docs/INI-FORMAT.md
$dir/docs/SILPHEED-SAVE-FORMAT.md
$dir/docs/TESTING.md
EOS
if cmp -s "$work/want" "$work/got"; then
    ok
else
    not_ok "entries differ"
    diff "$work/want" "$work/got" | sed 's/^/    /'
fi

# times (zipinfo -T: yyyymmdd.hhmmss, the 7th field)
bad=$(TZ=UTC zipinfo -T -l "$zip" | awk '$7 ~ /^[0-9]{8}\.[0-9]{6}$/ && $7 != "19800101.000000" { print $NF }')
if [ -z "$bad" ]; then ok; else not_ok "entries without the fixed time: $bad"; fi

# README's relative links
unzip -q "$zip" -d "$work"
links=$(grep -o '](\([^)#]*\))' "$work/$dir/README.md" | sed 's/^](//; s/)$//' |
        grep -v '^[a-z][a-z]*:' | grep -v '^$')
[ -n "$links" ] || not_ok "README.md has no relative links to check"
for l in $links; do
    if [ -f "$work/$dir/$l" ]; then ok; else not_ok "README.md link $l is not in the ZIP"; fi
done

# the program
if cmp -s "$prog" "$work/$dir/SILPHSAV.COM"; then ok; else not_ok "packaged SILPHSAV.COM differs from $prog"; fi

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
