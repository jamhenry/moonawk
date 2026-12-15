# MoonAWK

A POSIX AWK interpreter written in MoonBit, with an emphasis on
conformance testing against [The One True Awk](https://github.com/onetrueawk/awk).

> Status: December 2026. The core language is complete: hand-written lexer
> and parser, tree-walking interpreter with AWK value semantics, a POSIX ERE
> engine, the full builtin set including `printf` formats, I/O redirection
> (`>`, `>>`, `<`), every POSIX form of `getline`, output pipes
> (`print | cmd`), `close()`, `fflush()` and `system()` (subprocesses on
> native targets), a CLI and an embeddable library API. CI runs 96 unit
> tests on wasm/wasm-gc/js/native and a differential conformance suite
> against `original-awk`: 29 of 29 suites pass byte for byte (the skipped
> suites and the reasons are listed in
> [conformance/README.md](conformance/README.md)). gawk extensions
> (`gensub`, `FPAT`, coprocesses, CSV mode, ...) and multi-byte character
> semantics are out of scope.

## Why

AWK remains the shortest path for many log-processing and data-cleaning
tasks, and a well-tested interpreter doubles as an embeddable scripting
layer for MoonBit applications. mooncakes already has
[`zhengming2004/awk`](https://github.com/zhengming2004/moonbit-awk)
(record/CSV processing; its README says it is not POSIX/GNU AWK
compatible and leaves files, pipes and stdio to a Node host) and
`cli/awk` (a MoonX awk command built on it). MoonAWK targets the full
POSIX scope in MoonBit, with native subprocesses and byte-exact
conformance evidence against The One True Awk's own test suite.

## Design

- Hand-written lexer with AWK's context-sensitive regex/division rule.
- Recursive-descent parser producing a small AST.
- Tree-walking interpreter with explicit AWK value semantics
  (uninitialized / number / string / strnum).
- Own POSIX ERE engine (leftmost-longest match; escapes and bracket
  classes follow onetrueawk's tokenizer, including octal/hex escapes and
  reversed-range behavior).
- Byte-transparent strings, so field and I/O handling stay byte exact.
- CLI (`moonawk`) and library API (`@moonawk.interpret`) on the same core.

## Layout

```text
lexer.mbt, token.mbt   lexical layer
ast.mbt, parser.mbt    AST and recursive-descent parser
value.mbt, interp.mbt  runtime values and evaluator
fmt.mbt                printf engine (also CONVFMT/OFMT)
regex.mbt              POSIX ERE engine
builtins.mbt           builtin functions
byteio.mbt, stdin_*    byte-transparent I/O adapters per target
cmd/main               CLI entry point
examples/              runnable scenarios from the project pitch
conformance/           vendored onetrueawk test suite and differential runner
```

## Usage

As a library (`moon add jamhenry/moonawk`):

```moonbit
let out = @moonawk.interpret("$3 == \"dev\" { print $1 }", input)
```

The call runs the script fully in memory and returns the accumulated output,
so embedding needs no process or temporary files.

As a CLI:

```sh
moon build --target native --release
_build/native/release/build/cmd/main/main.exe '{print $1}' access.log
```

The CLI also builds for the other targets: `moon build --target js
--release` produces a Node entry point (`node .../cmd/main/main.js '...'`),
and the wasm-gc build runs under `moonrun`. See
[examples/](examples/README.md) for the log-aggregation, embedded and
CSV de-duplication scenarios.

## Testing

```sh
moon check --deny-warn
moon test --target all
moon fmt --check
```

Conformance (Linux, with `original-awk` installed and `LC_ALL=C.UTF-8`):

```sh
conformance/run.sh path/to/moonawk
```

CI runs the same suite against every push; see
[conformance/README.md](conformance/README.md) for provenance, skips and the
list of known deviations.

## Limitations

- Subprocess features (`print | cmd`, `cmd | getline`, `system()`) need a
  native build. On wasm/wasm-gc/js, `system()` returns -1 and pipe
  operations raise `command pipes are not supported on this target`,
  because the sandbox has no process API.
- `cmd | getline` captures the command's whole output before the first
  record is read; there is no streaming from the child process.
- Strings are byte-transparent (equivalent to `LC_ALL=C`): `length`,
  `substr`, `index`, `.` and regexes work on bytes, so multi-byte UTF-8
  text has no character-level semantics. The `T.utf`/`T.utfre` suites are
  therefore not part of the passing set.
- Exact error-message wording is not matched to onetrueawk
  (`T.errmsg`/`T.lilly` are skipped).
- On wasm/wasm-gc/js builds, standard input (no file operands, `-f -`,
  `getline < "/dev/stdin"`) goes through `moonbitlang/x/fs` and
  `/dev/stdin`, which is unavailable on Windows hosts such as `moonrun`
  on Windows. Native builds use the C runtime and read stdin everywhere.
- Standard output is buffered in memory for the whole run and written at
  exit (or on `fflush()` / when a redirect is first opened), and `print >
  file` / `print >> file` re-sync the redirected file on every write.
  Typical log-processing jobs are fine; for very large outputs or
  redirected files prefer splitting the work or the native build.

## License

MoonAWK is released under Apache-2.0; see `LICENSE`. The vendored test corpus
in `conformance/testdir/` comes from The One True Awk and keeps its Lucent
permissive license (`conformance/testdir/LICENSE.onetrueawk`), with one
exception: `conformance/testdir/beebe.tar` is the GNU Awk test suite (Free
Software Foundation copyright, `beebe/Makefile` declares GPL-2.0-or-later)
and ships with the full GPLv2 text in `conformance/testdir/LICENSE.GPL-2.0`
and `beebe/COPYING` inside the archive. See `THIRD_PARTY_NOTICES.md` for
details.

Release `0.1.0` on mooncakes.io was packaged before the GPLv2 text for
`beebe.tar` was added and is superseded by `0.1.1`; use `0.1.1` or later,
which ships the license text and notices.
