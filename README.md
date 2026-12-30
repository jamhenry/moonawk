# MoonAWK

A POSIX.1-2017 (IEEE Std 1003.1-2017) awk interpreter written in MoonBit,
with an emphasis on conformance testing against
[The One True Awk](https://github.com/onetrueawk/awk).

> Status: December 2026. The core language is complete: hand-written lexer
> and parser, tree-walking interpreter with AWK value semantics, a POSIX ERE
> engine, the full builtin set including `printf` formats, I/O redirection
> (`>`, `>>`, `<`), every POSIX form of `getline`, output pipes
> (`print | cmd`), `close()`, `fflush()` and `system()` (subprocesses on
> native targets), a CLI and an embeddable library API. Native and Node.js
> CLI builds stream standard output in bounded chunks (standard input,
> regular input files and native `cmd | getline` also stream records), and
> native, Node.js and wasm builds buffer redirected files through file
> handles. CI runs 118 tests (116 unit tests
> and 2 API doc-tests) on wasm/wasm-gc/js/native and a differential
> conformance suite against `original-awk`: 33 of 33 suites pass byte for
> byte, including `T.utf`, `T.utfre`, `T.utf8bad` and `T.latin1` (the skipped
> suites and the reasons are listed in
> [conformance/README.md](conformance/README.md)).
> Locale semantics follow POSIX.1-2017: `LC_CTYPE`, `LC_COLLATE` and
> `LC_NUMERIC` are resolved from `LC_ALL`, the category variables and `LANG`
> through built-in deterministic locale profiles, with a self-checking
> `conformance/locale.sh` suite covering character handling, collation,
> numeric formatting and diagnostics. `FPAT` field splitting is supported
> (see Design); other gawk extensions (`gensub`, coprocesses, CSV mode, ...)
> are out of scope.

## Why

AWK remains the shortest path for many log-processing and data-cleaning
tasks, and a well-tested interpreter doubles as an embeddable scripting
layer for MoonBit applications. mooncakes already has
[`zhengming2004/awk`](https://github.com/zhengming2004/moonbit-awk)
(record/CSV processing; its README says it is not POSIX/GNU AWK
compatible and leaves files, pipes and stdio to a Node host) and
`cli/awk` (a MoonX awk command built on it). MoonAWK targets the full
POSIX.1-2017 awk scope in MoonBit, including locale semantics, with native
subprocesses and byte-exact conformance evidence against The One True Awk's
own test suite.

## Design

- Hand-written lexer with AWK's context-sensitive regex/division rule.
- Recursive-descent parser producing a small AST, with a static context pass
  rejecting `next`/`nextfile` inside functions or in `BEGIN`/`END`,
  `break`/`continue` outside loops, and `return` outside functions before
  any block runs (CLI exit status 2).
- Tree-walking interpreter with explicit AWK value semantics
  (uninitialized / number / string / strnum).
- Own POSIX ERE engine (leftmost-longest match; escapes and bracket
  classes follow onetrueawk's tokenizer, including octal/hex escapes and
  reversed-range behavior).
- Locale-aware character strings: `LC_ALL`, the `LC_*` category variables
  and `LANG` select built-in deterministic locale profiles (C/POSIX,
  C.UTF-8, and UTF-8, Latin-1, KOI8-R or ASCII language locales) following
  the POSIX precedence rules. I/O decodes and encodes bytes using `LC_CTYPE`,
  `length`, `substr`, `index`, `match`/`RSTART`/`RLENGTH`, regex `.` and
  bracket ranges, `split` with `FS=""`, `printf` widths/precision and `%c`,
  and `toupper`/`tolower` work on characters rather than bytes. Under a
  UTF-8 profile ill-formed bytes count as one character each and round-trip
  unchanged (like onetrueawk's `u8_rune()`); under C and single-byte
  profiles every byte is one character.
- `LC_COLLATE` drives string comparisons and regex bracket ranges and
  equivalence classes: code-point order for C/C.UTF-8, and a built-in
  multi-level language collation (accented Latin letters sort with their
  base letter, ligatures expand, casing breaks ties) with Swedish/Finnish,
  Danish/Norwegian and Spanish tailoring in matching language locales.
- `LC_NUMERIC` selects the decimal separator for numeric input, string to
  number conversion and `printf`/`OFMT`/`CONVFMT` output. Numeric strings
  (input fields, `getline` values, string-to-number conversions and `-v` or
  operand `name=value` assignments) accept both `.` and the locale radix as
  a single decimal separator; only program source literals always use `.`.
  `LC_MESSAGES` diagnostics are English. Locale is resolved once at startup
  from the environment.
- `FPAT` field splitting: after `FPAT` is assigned (and its value is not
  `""`), fields are the non-empty, non-overlapping matches of the `FPAT`
  regular expression, with unmatched text between matches skipped. The last
  assignment to `FPAT` or `FS` wins (`FS` switches back to `FS` splitting);
  on the command line `-F` is applied before `-v` assignments. Fields are
  split once per record using the separator in effect at split time, so
  changing `FS` or `FPAT` afterwards does not resplit already split fields,
  while assigning `$0` resplits and assigning `$n` rebuilds `$0` with `OFS`.
  An empty record or a record with no non-empty match gives `NF = 0`.
- `split(s, arr, sep)` with a regex literal third argument (such as
  `split(s, a, / /)`) uses pure regular-expression matching, so `/ /` splits
  on each individual space rather than collapsing runs of blanks like the
  string separator `" "` (or an omitted third argument, which uses `FS`).
- CLI (`moonawk`) and library API (`@moonawk.interpret`) on the same core.

## Layout

```text
lexer.mbt, token.mbt   lexical layer
ast.mbt, parser.mbt    AST and recursive-descent parser
value.mbt, interp.mbt  runtime values and evaluator
fmt.mbt                printf engine (also CONVFMT/OFMT)
locale.mbt             locale profiles: charsets, collation, numeric radix
regex.mbt              POSIX ERE engine
builtins.mbt, case.mbt  builtin functions and Unicode case mapping
byteio.mbt, stdin_*, redirect_*  UTF-8 I/O codecs and per-target I/O adapters
cmd/main               CLI entry point
examples/              runnable scenarios from the project pitch
conformance/           vendored onetrueawk test suite and differential runner
```

## Installation

Requires a MoonBit toolchain with `moonc` 1.0.0-rc3 or newer
(`moon version --all` to check; CI builds and tests on `moonc` 1.0.0-rc3).

To use MoonAWK as a library in another MoonBit module:

```sh
moon add jamhenry/moonawk
```

Then add `"jamhenry/moonawk" @moonawk` to `import` in your package's
`moon.pkg` (see `examples/embed/moon.pkg` for a complete manifest).

To build the `moonawk` CLI from a source checkout:

```sh
git clone https://github.com/jamhenry/moonawk.git
cd moonawk
moon build cmd/main --target native --release   # native binary (C toolchain / MSVC)
moon build cmd/main --target wasm-gc --release   # wasm-gc binary, runs under moonrun
```

## Usage

As a library (with `import { "jamhenry/moonawk" @moonawk }` in `moon.pkg`):

```moonbit
let input = "moonbitlang/x 0.5.10 runtime\n" +
  "moonbitlang/core 0.6.0 runtime\n" +
  "tooling/cli 1.2.0 dev\n"
let out = @moonawk.interpret("$3 == \"dev\" { print $1 }", input) catch {
  @moonawk.AwkError(msg) => {
    println(msg)
    ""
  }
  _ => ""
}
```

Here `out` is `"tooling/cli\n"`; this exact snippet is checked by the
`README library example` test in `moonawk_test.mbt`. The call runs the
script fully in memory and returns the accumulated output, so embedding
needs no process or temporary files. Syntax and runtime errors raise
`@moonawk.AwkError(msg)`. `interpret_with_locale(program, input, locale)`
takes an explicit `Locale` profile instead of reading locale variables
from the process environment like `interpret`. Both `interpret` and
`interpret_with_locale` also have runnable `# Example` doc-tests in their
API doc comments that `moon test` compiles and runs.

As a CLI, build and run against the bundled sample data (current `moon`
names the native binary `main.exe` on all hosts; older Linux/macOS builds
name it `main` — check `_build/native/release/build/cmd/main/` if unsure):

```sh
moon build cmd/main --target native --release
_build/native/release/build/cmd/main/main.exe '{print $1}' examples/logagg/access.log
```

Expected output:

```text
10.0.0.7
10.0.0.9
10.0.0.7
```

Or run without a separate build step (`--` passes the rest as awk arguments):

```sh
moon run cmd/main --target native --release -- '{print $1}' examples/logagg/access.log
```

The wasm-gc build runs under `moonrun`, and both file operands and standard
input work on Windows too (see Limitations for the Windows `moonrun` output
fallback):

```sh
moon build cmd/main --target wasm-gc --release
moonrun _build/wasm-gc/release/build/cmd/main/main.wasm '{print $1}' examples/logagg/access.log
```

It also builds for js: `moon build cmd/main --target js --release` produces
a Node.js entry point (`node _build/js/release/build/cmd/main/main.js '...'`).
See [examples/](examples/README.md) for the log-aggregation, embedded and
CSV de-duplication scenarios. CI runs all three scenarios and checks the
quick-start outputs above on Linux on every push.

## Testing

```sh
moon check --deny-warn
moon build --target all --release
moon test --target all
moon fmt --check
```

On a host without a native C toolchain or Node.js, pass `--target wasm-gc` or
`--target wasm` to `moon test` instead of `--target all`. CI runs `moon check`,
a release `moon build --target all`, `moon test --target all` (debug and
release) on Linux, macOS and Windows, plus the native Linux checks below.

Conformance against POSIX.1-2017 (IEEE Std 1003.1-2017), on Linux with
`original-awk` installed and `LC_ALL=C.UTF-8`:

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
- Input streams (`cmd | getline` on native, standard input and regular input
  files on native/Node `js`) are read on demand in 64 KiB byte chunks,
  carrying incomplete multibyte sequences over to the next chunk. When `RS`
  is a single character (the default newline) or paragraph mode (`RS=""`),
  records are returned incrementally as data arrives; with a multi-character
  regular-expression `RS`, the stream's whole output is read to EOF before
  the first record is split. On `wasm`/`wasm-gc`, standard input is loaded
  once on first read and served from a shared 64 KiB-slice cursor (shared by
  bare `getline`, main-input `-`, `getline < "-"` and `getline < "/dev/stdin"`),
  and each opened regular input file is loaded once per open handle and
  served in 64 KiB slices.
- Locale profiles are built in and deterministic rather than read from the
  host's locale archive. Names follow
  `language[_territory][.codeset][@modifier]`: codesets UTF-8/`utf8`,
  Latin-1 (`ISO-8859-1`/`latin1`), KOI8-R (`KOI8-R`/`koi8-r`) and ASCII are
  recognised, no codeset means Latin-1 for language locales, and modifiers
  are ignored; unknown names, codesets or invalid syntax fall back to the C
  profile for that category.
  Collation is a built-in approximation of the UCA with Latin accent and
  ligature tables plus sv/fi, da/nb/nn/no and es tailoring, not the full
  locale data of glibc; `LC_MESSAGES` has an English catalog only. Other
  single-byte codesets (for example KOI8-U) fall back to C rather than being
  modelled. Raw non-UTF-8 command-line bytes are read verbatim on POSIX
  native builds; other targets pass arguments through the host's Unicode
  argv.
- `FPAT` support covers field splitting by regular-expression matches, not
  gawk's full extension surface: `PROCINFO` is not implemented, and
  assigning `FPAT = ""` falls back to `FS` rather than matching empty
  strings at every position as gawk does.
- Exact error-message wording is not matched to onetrueawk
  (`T.errmsg`/`T.lilly` are skipped), and statement context errors are
  reported without a source line number (`syntax error: <detail>`).
- Under Node.js, the `js` build reads and writes file descriptors 0, 1 and 2
  directly through `node:fs` (`readSync`/`writeSync` with a null position),
  so main-input standard input, `getline < "/dev/stdin"`, `getline < "-"` and
  `-f -` work on Windows hosts as well as POSIX hosts, streaming records as
  described above. Writes to `/dev/stderr` go straight to fd 2 as
  `LC_CTYPE`-encoded bytes without reopening the file or adding a newline,
  and `/dev/stdout` shares the normal standard-output buffer. Command pipes
  (`print | cmd`, `cmd | getline`) and `system()` still have no process API
  on `js` (or on `wasm`/`wasm-gc`).
- On `wasm` and `wasm-gc` under `moonrun`, standard input (main input with no
  file operands, `getline < "/dev/stdin"`, `getline < "-"`, `-f -`) works on
  Windows as well as POSIX hosts through the host's stdin import. On Windows
  `moonrun` (observed with `moonrun`), output through `x/fs` to `/dev/stdout`
  and `/dev/stderr` fails on those device files and falls back to the
  runtime's `println`/`eprintln`: a single trailing newline is stripped
  before printing so newline-terminated chunks round-trip unchanged, but
  output chunks that do not end in a newline gain one, output is re-encoded
  as UTF-8 by the runtime rather than the locale's `LC_CTYPE` bytes (so raw
  Latin-1/KOI8-R/C bytes are not preserved on that fallback path), and stderr
  fallback lands on stdout for `wasm-gc` and on stderr for `wasm`
  (`printf "abc"` to `/dev/stdout` prints `abc\n` on both). Native builds use
  the C runtime and are unaffected, and regular files stay exact through
  `x/fs`.
- On native and Node `js` CLI builds, standard output is streamed through a
  bounded buffer: it is flushed in 64K-character chunks, by `fflush()`,
  `close("/dev/stdout")`, before pipe/system commands, and at exit; native
  writes use the C runtime and Node `js` writes `LC_CTYPE`-encoded bytes to
  fd 1 via `node:fs.writeSync`. Library runs (`interpret()` and
  `interpret_with_locale()`) still collect standard output in memory for the
  returned string. On `wasm` and `wasm-gc` CLI builds standard output is not
  auto-flushed by chunk size: it accumulates until an explicit `fflush()` /
  `fflush("/dev/stdout")` / `close("/dev/stdout")` and is written out in full
  by `main` at exit (through `/dev/stdout` or the fallback above).
- Redirected regular files (`print > file` / `print >> file`) use buffered
  file handles on `native`, Node `js` and `wasm` (`x/fs` file handles; on
  Node.js they require Node.js 20.16+/22.3+): the first-open mode is kept
  until `close()`, and only pending bytes are written incrementally in
  64K-character chunks, on `fflush()`/`close()`, before `system()`, commands
  and `getline` read files, and at exit. Only `wasm-gc` batches redirected
  files without handles: it syncs at `fflush()`/`close()`, before `system()`
  or `getline` reads files, and at exit (no 64K auto-flush, so scripts that
  never call `fflush()` still write the file only once at close or exit).
  Because the `wasm-gc` host API only overwrites whole files, each sync with
  new output appends the newly encoded tail to the raw bytes currently on
  disk and writes them back in one call (existing bytes are never decoded
  and re-encoded, the in-memory buffer is released after each sync, and
  repeated `fflush()` with no new output does no disk writes). A loop that
  flushes after every line therefore still rewrites a growing file and is
  quadratic in bytes written on `wasm-gc`.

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
described above, `0.1.2` predates the explicit POSIX.1-2017 target wording,
`0.1.3` predates the documentation corrections above (runnable library
example, Windows-host stdout/stderr limitation, exact conformance counts),
and `0.1.4` predates the POSIX.1-2017 locale semantics (`LC_CTYPE`,
`LC_COLLATE`, `LC_NUMERIC`); `0.1.5` predates the native streaming I/O
changes above (bounded stdout buffering, buffered redirected files and
streaming `cmd | getline`); `0.1.6` predates the wasm/wasm-gc/js redirect
batching above; `0.1.7` predates the regex engine reuse and the blackbox
public API tests added since; `0.1.8` predates the `interpret` and
`interpret_with_locale` API doc-tests; `0.1.9` predates js file-handle
redirects and the regex repeat merging and invalid-code-point escape
fallback; and `0.1.10` predates `KOI8-R`, `FPAT`, `split` regex-literal
separators, statement context diagnostics, wasm file-handle redirects and
Node `js` fd 0/1/2 I/O above; `0.1.11` predates the streaming input-file and
standard-input chunking, `getline < "-"` and wasm/wasm-gc host stdin import
above; `0.1.12` still has `version()` returning `0.1.11`; `0.1.13` predates
the POSIX array element auto-creation on non-`in` reads, `ENVIRON` and
`FILENAME` numeric-string attributes, bare `exit` preserving the previous
exit status, and the lighter `wasm-gc` redirect sync above; use `0.1.14` or
later.
