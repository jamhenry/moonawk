# MoonAWK

A POSIX AWK interpreter written in MoonBit, with an emphasis on
conformance testing against [The One True Awk](https://github.com/onetrueawk/awk).

> Status: December 2026. The core language is complete: hand-written lexer
> and parser, tree-walking interpreter with AWK value semantics, a POSIX ERE
> engine, the full builtin set including `printf` formats, `print > file` /
> `getline < file`, `cmd | getline` (native targets), a CLI and an embeddable
> library API. CI runs 88 unit tests on wasm/wasm-gc/js/native and a
> differential conformance suite against `original-awk`: 22 of 22 suites
> pass byte for byte (skipped suites listed in
> [conformance/README.md](conformance/README.md)). gawk extensions
> (`gensub`, `FPAT`, coprocesses, CSV mode, ...) are out of scope.

## Why

MoonBit has no AWK implementation with systematic conformance evidence. AWK
remains the shortest path for many log-processing and data-cleaning tasks,
and a well-tested interpreter doubles as an embeddable scripting layer for
MoonBit applications.

## Design

- Hand-written lexer with AWK's context-sensitive regex/division rule.
- Recursive-descent parser producing a small AST.
- Tree-walking interpreter with explicit AWK value semantics
  (uninitialized / number / string / strnum).
- Own POSIX ERE engine (leftmost-longest match, UTF-8 aware).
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

```sh
moon build --target native --release
_build/native/release/build/cmd/main/main.exe '{print $1}' access.log
```

See [examples/](examples/README.md) for the log-aggregation, embedded and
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

- Output pipes (`print | cmd`) and `system()` are not implemented.
- `cmd | getline` runs on native targets only, buffering the whole command
  output eagerly; wasm/js cannot spawn processes.
- Exact error-message wording is not matched to onetrueawk.

## License

Apache-2.0. The vendored test corpus originates from The One True Awk and
keeps its Lucent permissive license; see `conformance/testdir/LICENSE.onetrueawk`.
