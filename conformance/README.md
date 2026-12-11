# Conformance test corpus

The `testdir/` directory vendors the test suite of
[The One True Awk](https://github.com/onetrueawk/awk) (commit
`72e9b56caddb4a6f8d1405315a5183c26b8650a4`, 2026-11-06). The files are kept
unmodified. They are distributed under the Lucent permissive license; see
`testdir/LICENSE.onetrueawk`.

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
True Awk). `SKIP` overrides the default skip list `"T.csv T.errmsg"`:
`T.csv` tests the non-POSIX CSV mode and `T.errmsg` asserts the exact wording
of error messages, which POSIX does not standardize.

The harness needs a C compiler (`cc`) for `echo.c`, a helper that writes its
arguments unchanged for the tests to consume.
