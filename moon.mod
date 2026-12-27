// Learn more about moon.mod configuration:
// https://docs.moonbitlang.com/en/latest/toolchain/moon/module.html
//
// To add a dependency, run this command in your terminal:
//   moon add moonbitlang/x
//
// Or manually declare it in `import`, for example:
// import {
//   "moonbitlang/x@0.4.6",
// }

name = "jamhenry/moonawk"

version = "0.1.10"

readme = "README.md"

repository = "https://github.com/jamhenry/moonawk"

license = "Apache-2.0"

keywords = [ "awk", "interpreter", "text-processing", "posix" ]

preferred_target = "wasm"

description = "A POSIX.1-2017 AWK interpreter in MoonBit"

import {
  "moonbitlang/x@0.5.10",
}
