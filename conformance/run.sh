#!/bin/sh
# Differential conformance harness for MoonAWK.
#
# Regression tests (t.*, p.*) are executed twice - once with a reference awk
# and once with MoonAWK - and the outputs are compared. The T.* tests are
# self-checking: they compute expected results by other means and print
# "failed" on a mismatch.
#
# Usage:
#   conformance/run.sh path/to/moonawk
#
# Environment:
#   REF_AWK  reference awk binary (default: original-awk)
#   SKIP     space separated T.* tests to skip (default: "T.csv T.errmsg")

set -u

here=$(cd "$(dirname "$0")" && pwd)
awk_bin=${1:-${MOONAWK:-}}
ref_awk=${REF_AWK:-original-awk}
skip=${SKIP:-T.csv T.errmsg}

if [ -z "$awk_bin" ]; then
  echo "usage: $0 path/to/moonawk" >&2
  exit 2
fi

case $awk_bin in
  /*) ;;
  *) awk_bin=$(cd "$(dirname "$awk_bin")" && pwd)/$(basename "$awk_bin") ;;
esac
if ! command -v "$awk_bin" >/dev/null 2>&1 && [ ! -x "$awk_bin" ]; then
  echo "moonawk binary not found: $awk_bin" >&2
  exit 2
fi
if ! command -v "$ref_awk" >/dev/null 2>&1; then
  echo "reference awk not found: $ref_awk (set REF_AWK)" >&2
  exit 2
fi
if ! command -v cc >/dev/null 2>&1; then
  echo "a C compiler (cc) is required to build the test helper echo.c" >&2
  exit 2
fi

work=$(mktemp -d) || exit 2
trap 'rm -rf "$work"' EXIT INT TERM
cp -R "$here/testdir/." "$work/" || exit 2
cd "$work" || exit 2

cc echo.c -o echo || {
  echo "failed to compile echo.c" >&2
  exit 2
}

pass=0
fail=0

compare() {
  label=$1
  shift
  oldawk=$ref_awk awk=$awk_bin sh "$@" >"$label.log" 2>&1
  if grep -Eq 'BAD|failed' "$label.log"; then
    echo "FAIL $label"
    grep -E 'BAD|failed' "$label.log" | head -5 | sed 's/^/  /'
    fail=$((fail + 1))
  else
    echo "PASS $label"
    pass=$((pass + 1))
  fi
}

compare t-suite Compare.t t.*
compare p-suite Compare.p p.*

for t in T.*; do
  case " $skip " in
    *" $t "*)
      echo "SKIP $t"
      continue
      ;;
  esac
  oldawk=$ref_awk awk=$awk_bin sh "$t" >"$t.log" 2>&1
  if grep -Eq 'BAD|failed' "$t.log"; then
    echo "FAIL $t"
    grep -E 'BAD|failed' "$t.log" | head -5 | sed 's/^/  /'
    fail=$((fail + 1))
  else
    echo "PASS $t"
    pass=$((pass + 1))
  fi
done

echo "----------------------------------------"
echo "suites passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
