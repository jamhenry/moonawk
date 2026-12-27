///|
/// MoonAWK: a POSIX AWK interpreter written in MoonBit.
///
/// Layers: token/lexer -> ast/parser -> value/interpreter -> CLI.
/// The regex engine and IO adapter live beside the interpreter.

///|
pub fn version() -> String {
  "0.1.10"
}
