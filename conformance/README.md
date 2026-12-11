# Conformance test corpus

The `testdir/` directory vendors the test suite of
[The One True Awk](https://github.com/onetrueawk/awk) (commit
`72e9b56caddb4a6f8d1405315a5183c26b8650a4`, 2026-11-06). They are distributed
under the Lucent permissive license; see `testdir/LICENSE.onetrueawk`.

Local modifications, kept deliberately small:

- `T.arnold` takes the awk binary from the `awk` environment variable and
  supports `ARNOLD_SKIP` to omit individual fixtures, so the harness can
  point it at the implementation under test and skip cases that need
  `system()`.

Excluded from the vendor:

- `tt.*` and `Compare.tt` (timing tests that build a ~5 MB input),
- `bib` (the 4 MB corpus only used by the timing tests).

## How the tests work

- `t.*` (about 160 files) and `p.*` (about 50 files) are regression programs.
  `Compare.t` / `Compare.p` run each program with a reference awk (`oldawk`)
  and with the implementation under test (`awk`), then diff the outputs.
- `T.*` (about 30 scripts) are self-checking: they compute expected results
  by independent means and print `failed` on a mismatch. `T.re` and `T.sub`
  generate and verify regular-expression and substitution cases.

## Running

```sh
# Linux: sudo apt-get install original-awk
conformance/run.sh /path/to/moonawk
```

`REF_AWK` selects the reference binary (default `original-awk`, i.e. The One
True Awk).

MoonAWK implements input command pipes (`cmd | getline`) on native targets
by running the command eagerly and buffering its output; `close(cmd)` then
reports the command's exit status. Output pipes (`print | cmd`) and
`system()` are not implemented yet, and the wasm/js targets cannot spawn
commands, so the default `SKIP` list leaves out the suites that depend on
them: `T.system T.close T.redir T.getline T.expr T.re T.lilly T.sub T.utf
T.utfre`. `T.csv` tests the non-POSIX CSV mode, `T.errmsg` asserts exact
error wording, `T.gawk` tests gawk extensions, and `T.latin1` needs an 8-bit
locale; these are skipped for POSIX scope. Inside `T.arnold`, the `space`
(pipes) and `system-status` (`system()`) fixtures are skipped.

From the regression suites, individual cases are excluded for the same
reasons: `t.in t.in1 t.pipe`, `p.48 p.49 p.50` (pipes or `system()`),
`t.randk p.48b` (C `rand()` sequences are implementation-defined) and
`p.43 t.in2 t.intest2` (their output of a `for (k in arr)` loop depends on
hash iteration order, which the standard leaves unspecified). One T.*
subtest is filtered by the report helper rather than skipped: `T.argv`'s
"delete ARGV" check asserts that `ARGV[0]` is literally `../a.out` (the
onetrueawk local build layout) and prints `ARGV` entries in onetrueawk's
hash order, so no separately built interpreter can reproduce it. Everything
else runs and is compared byte for byte against the reference awk.

The harness needs a C compiler (`cc`) for `echo.c`, a helper that writes its
arguments unchanged for the tests to consume.
