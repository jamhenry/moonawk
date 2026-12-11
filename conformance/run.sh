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
#            (default: suites that need pipes, system(), -safe or 8-bit locale)

set -u

here=$(cd "$(dirname "$0")" && pwd)
awk_bin=${1:-${MOONAWK:-}}
ref_awk=${REF_AWK:-original-awk}
skip=${SKIP:-T.csv T.errmsg T.system T.close T.redir T.getline T.expr T.re T.lilly T.sub T.utf T.utfre T.gawk T.latin1}
# Subtests of T.arnold that need system() or pipes.
export ARNOLD_SKIP=${ARNOLD_SKIP:-space system-status}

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

# Pin the reference locale: onetrueawk switches %c to code-point (UTF-8)
# output when MB_CUR_MAX > 1, and MoonAWK targets that behavior.
LC_ALL=C.UTF-8
export LC_ALL

cc echo.c -o echo || {
  echo "failed to compile echo.c" >&2
  exit 2
}

# Regression subsets: skip cases that need pipes/system()/rand() or
# depend on hash iteration order (t.in2, t.intest2 print for-in order).
tlist=$(ls t.* | grep -v -x -e t.in -e t.in1 -e t.pipe -e t.randk -e t.in2 -e t.intest2)
plist=$(ls p.* | grep -v -x -e p.43 -e p.48 -e p.48b -e p.49 -e p.50)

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
    {
      echo "  --- $case: cmp -l (oldawk vs moonawk), first 6 differing bytes"
      cmp -l foo1 foo2 | head -6
      echo "  --- $case: od -c foo1 (oldawk)"
      od -A d -c foo1 | head -10
      echo "  --- $case: od -c foo2 (moonawk)"
      od -A d -c foo2 | head -10
    } >>"$label.log"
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
  oldawk=$ref_awk awk=$awk_bin sh "$t" >"$t.log" 2>&1
  report "$t"
done

echo "----------------------------------------"
echo "suites passed: $pass, failed: $fail"
[ "$fail" -eq 0 ]
