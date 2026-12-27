# Conformance test corpus

The `testdir/` directory vendors the test suite of
[The One True Awk](https://github.com/onetrueawk/awk) (commit
`72e9b56caddb4a6f8d1405315a5183c26b8650a4`, 2026-11-06). Those files are
distributed under the Lucent permissive license; see
`testdir/LICENSE.onetrueawk`.

One fixture is not covered by that license: `testdir/beebe.tar` is the GNU Awk
test suite contributed by Nelson H. F. Beebe. Its `beebe/Makefile` carries a
Free Software Foundation copyright and declares GPL-2.0-or-later. The full
GPLv2 text ships in `testdir/LICENSE.GPL-2.0` and as `beebe/COPYING` inside
the archive; see `../THIRD_PARTY_NOTICES.md`. The `T.beebe` suite unpacks and
runs it.

Local modifications, kept deliberately small:

- `T.arnold` takes the awk binary from the `awk` environment variable and
  supports `ARNOLD_SKIP` to omit individual fixtures. The harness points it
  at the implementation under test; `ARNOLD_SKIP` defaults to empty, so all
  fixtures run.
- `beebe.tar` has `beebe/COPYING` (the GPLv2 text) added; no test file was
  changed.

Excluded from the vendor:

- `tt.*` and `Compare.tt` (timing tests that build a ~5 MB input),
- `bib` (the 4 MB corpus only used by the timing tests).

## How the tests work

- `t.*` (167 files) and `p.*` (58 files) are regression programs.
  `Compare.t` / `Compare.p` run each program with a reference awk (`oldawk`)
  and with the implementation under test (`awk`), then diff the outputs.
- `T.*` (34 scripts) are self-checking: they compute expected results
  by independent means and print `failed` on a mismatch. `T.re` and `T.sub`
  generate and verify regular-expression and substitution cases, and the
  `T.*` drivers may spawn the interpreter as `../a.out`.

## Running

```sh
# Linux: sudo apt-get install original-awk
conformance/run.sh /path/to/moonawk
```

`REF_AWK` selects the reference binary (default `original-awk`, i.e. The One
True Awk), `SKIP` overrides the list of skipped `T.*` suites, and the harness
exports `LC_ALL=C.UTF-8` for the reference runs to match onetrueawk's `%c`
behavior. The harness copies `testdir/` into a temporary directory and
installs the implementation under test as `../a.out` there, because the
self-checking suites spawn it by that onetrueawk build path. A C compiler
(`cc`) is required to build the `echo` helper.

The target specification is POSIX.1-2017 (IEEE Std 1003.1-2017). Locale
semantics come from built-in locale profiles resolved from `LC_ALL`, `LC_*`
and `LANG` (precedence and profiles are described in `../README.md`), so the
tests do not depend on locales installed on the host. `conformance/locale.sh`
is a self-checking suite for `LC_CTYPE`, `LC_COLLATE`, `LC_NUMERIC` and
`LC_MESSAGES` that runs every case under an explicit locale environment.

## Subprocess features

Native builds implement the POSIX subprocess features:

- `cmd | getline` runs the command through the shell and streams its output
  record by record for single-character `RS` (the default newline) and
  paragraph mode (`RS=""`); a multi-character regex `RS` reads the command's
  whole output before splitting;
- `print | cmd` streams output to the command; `close(cmd)` finishes it
  (returning 0, or -1 when the target was never open or closing failed) and
  `fflush(cmd)` flushes without closing;
- `system()` returns the command's exit status, with onetrueawk's
  `256 + signal` convention for signal deaths and -1 when `system(3)` fails;
- `getline < file`, `> file`, `>> file` and the `/dev/stdout`,
  `/dev/stderr`, `/dev/stdin` streams are handled by the same UTF-8 I/O
  layer.

The wasm/wasm-gc/js targets have no process API: there `system()` returns -1
and pipe operations raise
`command pipes are not supported on this target`.

## Skips

By default the harness leaves out four `T.*` suites:

- `T.csv` — gawk's non-POSIX CSV mode;
- `T.errmsg` — asserts exact error-message wording;
- `T.lilly` — diffs syntax-diagnostic wording against the awk on `PATH`;
- `T.gawk` — gawk-adapted expectations. Still skipped by the harness; run
  standalone with LF line endings and the harness `echo` helper
  (`cc echo.c -o echo`), 25 of its 27 active `cmp -s` subtests pass
  (`convfmt` is commented out upstream; passing subtests include `arrayref`,
  `splitwht` and `fsrs`). The two remaining failures are `backsub` and `backgsub2`, which
  assert gawk-specific backslash escaping in `sub`/`gsub` replacements.

`T.latin1` packs a Latin-1 program into shell arguments and runs in a
single-byte locale, so the harness runs it with `LC_ALL=C` instead of the
default `LC_ALL=C.UTF-8`.

Strings use UTF-8 character semantics under the harness default
`LC_ALL=C.UTF-8` profile: `length`, `substr`, `index`, `match`/`RSTART`/
`RLENGTH`, regex `.`, bracket ranges, `split` with `FS=""`, `printf` widths
and precision, `%c`, and `toupper`/`tolower` count characters, not bytes.
Ill-formed UTF-8 bytes each count as one character and round-trip unchanged
through I/O, matching onetrueawk's `u8_rune()`; the `T.utf`, `T.utfre` and
`T.utf8bad` suites all run and pass. Under `LC_ALL=C` the same operations
fall back to one character per byte, as POSIX requires.

Everything else runs and is compared byte for byte against the reference
awk, including the self-checking `T.expr`, `T.re`, `T.sub`, `T.system`,
`T.close`, `T.redir` and `T.getline` suites and the pipe/system-dependent
`t.in`, `t.in1`, `t.pipe`, `p.48`, `p.49`, `p.50` regression programs:
33 of 33 suites pass on Linux native (the suites counted are `t-suite`,
`p-suite`, the 30 runnable `T.*` scripts and `locale.sh`).

Five regression cases are excluded for reasons the standard leaves
unspecified, not because of missing features:

- `t.randk`, `p.48b` — their output depends on C `rand()` sequences, which
  are implementation-defined;
- `p.43`, `t.in2`, `t.intest2` — their output depends on `for (k in arr)`
  hash iteration order.

One self-check is filtered by the report helper instead of being skipped:
`T.argv`'s "delete ARGV" subtest asserts that `ARGV[0]` is literally
`../a.out` and prints `ARGV` entries in onetrueawk's hash order, which no
separately built interpreter can reproduce.
