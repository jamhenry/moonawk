///|
/// Lexical token categories of the AWK language.
///
/// Literal payloads are decoded at lex time: `Number` carries the numeric
/// value, `Str` the unescaped string content, `Regex` the raw ERE source
/// (backslash escapes other than `\/` are preserved for the regex engine).
#derive(Eq, @debug.Debug)
pub(all) enum TokenKind {
  Eof
  Newline
  Number(Double)
  Str(String)
  Regex(String)
  Ident(String)

  // Keywords
  KwBegin
  KwEnd
  KwFunction
  KwIf
  KwElse
  KwWhile
  KwFor
  KwDo
  KwBreak
  KwContinue
  KwNext
  KwNextFile
  KwExit
  KwReturn
  KwDelete
  KwIn
  KwGetline
  KwPrint
  KwPrintf

  // Punctuation
  LBrace
  RBrace
  LParen
  RParen
  LBracket
  RBracket
  Semicolon
  Comma
  Question
  Colon
  Dollar

  // Operators
  Assign
  AddAssign
  SubAssign
  MulAssign
  DivAssign
  ModAssign
  PowAssign
  Incr
  Decr
  Plus
  Minus
  Star
  Slash
  Percent
  Caret
  EqOp
  NeOp
  LtOp
  LeOp
  GtOp
  GeOp
  Match
  NotMatch
  AndAnd
  OrOr
  Not
  Pipe
  Append
  /// A lexical error. The scanner stops on the first error the parser reads.
  Invalid(String)
}

///|
/// A token produced by [Lexer::scan].
///
/// `start` and `end` are character offsets into the source (end exclusive).
/// The parser uses them to distinguish `f(x)` (call) from `f (x)`
/// (concatenation), so they must be exact.
#derive(Eq, @debug.Debug)
pub struct Token {
  kind : TokenKind
  line : Int32
  col : Int32
  start : Int32
  end : Int32
}
