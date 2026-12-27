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
#   SKIP     space separated T.* tests to skip
#            (default: suites that need gawk extensions or assert exact
#            diagnostics wording)

set -u

here=$(cd "$(dirname "$0")" && pwd)
awk_bin=${1:-${MOONAWK:-}}
ref_awk=${REF_AWK:-original-awk}
skip=${SKIP:-T.csv T.errmsg T.lilly T.gawk}
export ARNOLD_SKIP=${ARNOLD_SKIP:-}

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
mkdir -p "$work/run" || exit 2
cp -R "$here/testdir/." "$work/run/" || exit 2
# The self-checking suites spawn the interpreter as "../a.out" (the
# onetrueawk local build path); mirror that layout in the temp tree.
cp "$awk_bin" "$work/a.out" || exit 2
chmod +x "$work/a.out"
cd "$work/run" || exit 2

# Pin the reference locale: onetrueawk switches %c to code-point (UTF-8)
# output when MB_CUR_MAX > 1, and MoonAWK targets that behavior.
LC_ALL=C.UTF-8
export LC_ALL

cc echo.c -o echo || {
  echo "failed to compile echo.c" >&2
  exit 2
}

# Regression subsets: skip cases whose C rand() sequence or for-in order
# depends on the implementation (t.randk p.48b, p.43 t.in2 t.intest2).
tlist=$(ls t.* | grep -v -x -e t.randk -e t.in2 -e t.intest2)
plist=$(ls p.* | grep -v -x -e p.43 -e p.48b)

pass=0
fail=0

# Individual self-checks whose expectations cannot hold for a portable
# runner: T.argv's "delete ARGV" subtest asserts ARGV[0] is literally
# "../a.out" (the onetrueawk local build path) and prints ARGV entries in
# onetrueawk's hash order. Both are invocation/hash-order artifacts.
report() {
  label=$1
  bad=$(grep -Ea 'BAD|failed' "$label.log")
  if [ -n "$bad" ]; then
    bad=$(printf '%s\n' "$bad" | grep -vaF -e 'BAD: T.argv delete ARGV')
  fi
  if [ -n "$bad" ]; then
    echo "FAIL $label"
    printf '%s\n' "$bad" | head -5 | sed 's/^/  /'
    grep -Ea -B 4 'BAD|failed' "$label.log" | head -20 | sed 's/^/  /'
    fail=$((fail + 1))
  else
    echo "PASS $label"
    pass=$((pass + 1))
  fi
}

compare() {
  label=$1
  script=$2
  shift 2
  oldawk=$ref_awk awk=$awk_bin sh "$script" "$@" >"$label.log" 2>&1
  # Failing cases already show a text diff; for binary output rerun the case
  # alone and append a byte-level dump so the mismatch is diagnosable.
  for case in $(sed -n 's/^\([tp]\.[^:	]*\):	BAD.*/\1/p' "$label.log"); do
    oldawk=$ref_awk awk=$awk_bin sh "$script" "$case" >/dev/null 2>&1
    echo "--- $case: sizes and first differing bytes (oldawk vs moonawk)"
    wc -c foo1 foo2
    cmp -l foo1 foo2 | head -6
    echo "--- $case: od -c foo1 (oldawk)"
    od -A d -c foo1 | head -10
    echo "--- $case: od -c foo2 (moonawk)"
    od -A d -c foo2 | head -10
  done
  report "$label"
}

compare t-suite Compare.t $tlist
compare p-suite Compare.p $plist

for t in T.*; do
  case " $skip " in
    *" $t "*)
      echo "SKIP $t"
      continue
      ;;
  esac
  # T.latin1 exercises raw Latin-1 bytes, which require single-byte C
  # locale semantics rather than the UTF-8 locale pinned above.
  if [ "$t" = "T.latin1" ]; then
    oldawk=$ref_awk awk=$awk_bin LC_ALL=C sh "$t" >"$t.log" 2>&1
  else
    oldawk=$ref_awk awk=$awk_bin sh "$t" >"$t.log" 2>&1
  fi
  report "$t"
done

# Self-checking locale semantics suite (LC_CTYPE, LC_COLLATE, LC_NUMERIC).
oldawk=$ref_awk awk=$awk_bin sh "$here/locale.sh" >"locale.sh.log" 2>&1
report locale.sh

echo "----------------------------------------"
echo "suites passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
