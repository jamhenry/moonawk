# Examples

The three scenarios from the project pitch, each reproducible with the built
CLI. Build once:

```sh
moon build --target native --release
BIN=_build/native/release/build/cmd/main/main.exe   # main.exe on current moon; main on older builds
```

Every command below also works on the wasm-gc build through `moonrun`:

```sh
moon build --target wasm-gc
BIN="moonrun _build/wasm-gc/debug/build/cmd/main/main.wasm"
```

## 1. Log aggregation (`logagg/`)

```sh
$BIN '{c[$1]++} END {for (k in c) print c[k], k}' examples/logagg/access.log | sort -rn
```

Expected output:

```text
2 10.0.0.7
1 10.0.0.9
```

## 2. Embedded rule engine (`embed/`)

```sh
moon run examples/embed
```

Expected output: `tooling/cli`. The script runs in-process through
`@moonawk.interpret(program, input)`; the interpreter output is returned as
a string, no external process involved.

## 3. CSV de-duplication (`csv/`)

```sh
$BIN '!seen[$0]++' examples/csv/users.csv
```

Expected output:

```text
id,score
1,90
2,85
```
