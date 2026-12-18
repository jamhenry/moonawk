# MoonAWK

A POSIX.1-2017 (IEEE Std 1003.1-2017) awk interpreter written in MoonBit,
with an emphasis on conformance testing against
[The One True Awk](https://github.com/onetrueawk/awk).

> Status: December 2026. The core language is complete: hand-written lexer
> and parser, tree-walking interpreter with AWK value semantics, a POSIX ERE
> engine, the full builtin set including `printf` formats, I/O redirection
> (`>`, `>>`, `<`), every POSIX form of `getline`, output pipes
> (`print | cmd`), `close()`, `fflush()` and `system()` (subprocesses on
> native targets), a CLI and an embeddable library API. CI runs 101 unit
> tests on wasm/wasm-gc/js/native and a differential conformance suite
> against `original-awk`: 31 of 31 suites pass byte for byte, including
> `T.utf`, `T.utfre` and `T.utf8bad` for UTF-8 character semantics (the
> skipped suites and the reasons are listed in
> [conformance/README.md](conformance/README.md)). gawk extensions
> (`gensub`, `FPAT`, coprocesses, CSV mode, ...) are out of scope. The
> runtime locale is fixed to UTF-8; switching to non-UTF-8 legacy locales
> is outside the supported locale profile (see [Limitations](#limitations)).

## Why

AWK remains the shortest path for many log-processing and data-cleaning
tasks, and a well-tested interpreter doubles as an embeddable scripting
layer for MoonBit applications. mooncakes already has
[`zhengming2004/awk`](https://github.com/zhengming2004/moonbit-awk)
(record/CSV processing; its README says it is not POSIX/GNU AWK
compatible and leaves files, pipes and stdio to a Node host) and
`cli/awk` (a MoonX awk command built on it). MoonAWK targets the full
POSIX.1-2017 awk scope in MoonBit under a fixed UTF-8 locale, with native
subprocesses and byte-exact conformance evidence against The One True Awk's
own test suite.

## Design

- Hand-written lexer with AWK's context-sensitive regex/division rule.
- Recursive-descent parser producing a small AST.
- Tree-walking interpreter with explicit AWK value semantics
  (uninitialized / number / string / strnum).
- Own POSIX ERE engine (leftmost-longest match; escapes and bracket
  classes follow onetrueawk's tokenizer, including octal/hex escapes and
  reversed-range behavior).
- UTF-8 character strings: I/O decodes UTF-8 at the boundary and encodes on
  output, while ill-formed bytes count as one character each and round-trip
  unchanged (like onetrueawk's `u8_rune()`). `length`, `substr`, `index`,
  `match`/`RSTART`/`RLENGTH`, regex `.` and bracket ranges, `split` with
  `FS=""`, `printf` widths/precision and `%c`, and `toupper`/`tolower` work
  on characters, not bytes.
- CLI (`moonawk`) and library API (`@moonawk.interpret`) on the same core.

## Layout

```text
lexer.mbt, token.mbt   lexical layer
ast.mbt, parser.mbt    AST and recursive-descent parser
value.mbt, interp.mbt  runtime values and evaluator
fmt.mbt                printf engine (also CONVFMT/OFMT)
regex.mbt              POSIX ERE engine
builtins.mbt, case.mbt  builtin functions and Unicode case mapping
byteio.mbt, stdin_*    UTF-8 I/O codecs and stdin adapters per target
cmd/main               CLI entry point
examples/              runnable scenarios from the project pitch
conformance/           vendored onetrueawk test suite and differential runner
```

## Usage

As a library (`moon add jamhenry/moonawk`, plus
`import { "jamhenry/moonawk" @moonawk }` in your package's `moon.pkg`):

```moonbit
let out = @moonawk.interpret("$3 == \"dev\" { print $1 }", input) catch {
  @moonawk.AwkError(msg) => { println(msg); "" }
  _ => ""
}
```

The call runs the script fully in memory and returns the accumulated output,
so embedding needs no process or temporary files. Syntax and runtime errors
raise `@moonawk.AwkError(msg)`.

As a CLI:

```sh
moon build --target native --release
# main.exe on Windows, main on Linux/macOS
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

Conformance against POSIX.1-2017 (IEEE Std 1003.1-2017) (Linux, with
`original-awk` installed and `LC_ALL=C.UTF-8`):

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
- Locale handling is fixed to UTF-8: strings always use UTF-8 character
  semantics (matching the `LC_ALL=C.UTF-8` conformance run), `toupper` and
  `tolower` apply built-in Unicode simple case mappings, and switching to
  legacy 8-bit locales such as Latin-1 is not supported (`T.latin1` is
  skipped). This is a limitation of the supported locale profile, not a gap
  in the POSIX.1-2017 awk scope: the language, builtins, I/O, `getline`,
  pipes and `system()` are implemented in full.
- Exact error-message wording is not matched to onetrueawk
  (`T.errmsg`/`T.lilly` are skipped).
- On Windows hosts (observed with `moonrun` for the wasm-gc build), the
  wasm/wasm-gc/js builds cannot read standard input (no file operands, `-f -`,
  `getline < "/dev/stdin"`) because `moonbitlang/x/fs` has no `/dev/stdin`.
  Writes to `/dev/stdout` and `/dev/stderr` also fail there and fall back to
  the runtime's `println`/`eprintln`: output that does not end in a newline
  gains one, and on wasm-gc stderr output lands on stdout. Native builds use
  the C runtime and are unaffected, and `print > file` / `print >> file` stay
  exact through `x/fs`.
- Standard output is buffered in memory for the whole run and written at
  exit (or on `fflush()` / when a redirect is first opened), and `print >
  file` / `print >> file` re-sync the redirected file on every write, which
  is quadratic for many writes to one file. Typical log-processing jobs are
  fine; for very large outputs call `fflush()` periodically, split the work,
  or stream through `print | cmd`, and write large redirected files in
  smaller batches.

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
`beebe.tar` was added, `0.1.1` predates the UTF-8 character semantics
described above, `0.1.2` predates the explicit POSIX.1-2017 locale-profile
wording, and `0.1.3` predates the documentation corrections above (runnable
library example, Windows-host stdout/stderr limitation, exact conformance
counts); use `0.1.4` or later.
