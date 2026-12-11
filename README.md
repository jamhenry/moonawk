# MoonAWK

A POSIX AWK interpreter written in MoonBit, with an emphasis on
conformance testing against [The One True Awk](https://github.com/onetrueawk/awk).

> Status: work in progress (December 2026). The lexer and its unit tests are
> in place; the parser, interpreter, CLI execution and regex engine are being
> built toward the first release. The goal is a POSIX AWK subset - gawk
> extensions (`gensub`, `FPAT`, coprocesses, CSV mode, ...) are out of scope.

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
- CLI (`moonawk`) and library API on top of the same core.

## Layout

```text
lexer.mbt, token.mbt   lexical layer
parser/ast             parser and syntax tree (in progress)
value/interpreter      runtime and evaluation (in progress)
regex/                 POSIX ERE engine (in progress)
cmd/main               CLI entry point
conformance/           vendored onetrueawk test suite and differential runner
```

## Testing

```sh
moon check --deny-warn
moon test
moon fmt --check
```

Conformance (Linux, with `original-awk` installed):

```sh
conformance/run.sh path/to/moonawk
```

See [conformance/README.md](conformance/README.md) for provenance and details.

## License

Apache-2.0. The vendored test corpus originates from The One True Awk and
keeps its Lucent permissive license; see `conformance/testdir/LICENSE.onetrueawk`.
