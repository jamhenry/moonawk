///|
fn kind_tag(kind : TokenKind) -> String {
  match kind {
    Eof => "EOF"
    Newline => "NL"
    Number(v) => "NUM(\{v})"
    Str(v) => "STR(\{v})"
    Regex(v) => "RE(\{v})"
    Ident(v) => "ID(\{v})"
    KwBegin => "BEGIN"
    KwEnd => "END"
    KwFunction => "function"
    KwIf => "if"
    KwElse => "else"
    KwWhile => "while"
    KwFor => "for"
    KwDo => "do"
    KwBreak => "break"
    KwContinue => "continue"
    KwNext => "next"
    KwNextFile => "nextfile"
    KwExit => "exit"
    KwReturn => "return"
    KwDelete => "delete"
    KwIn => "in"
    KwGetline => "getline"
    KwPrint => "print"
    KwPrintf => "printf"
    LBrace => "{"
    RBrace => "}"
    LParen => "("
    RParen => ")"
    LBracket => "["
    RBracket => "]"
    Semicolon => ";"
    Comma => ","
    Question => "?"
    Colon => ":"
    Dollar => "$"
    Assign => "="
    AddAssign => "+="
    SubAssign => "-="
    MulAssign => "*="
    DivAssign => "/="
    ModAssign => "%="
    PowAssign => "^="
    Incr => "++"
    Decr => "--"
    Plus => "+"
    Minus => "-"
    Star => "*"
    Slash => "/"
    Percent => "%"
    Caret => "^"
    EqOp => "=="
    NeOp => "!="
    LtOp => "<"
    LeOp => "<="
    GtOp => ">"
    GeOp => ">="
    Match => "~"
    NotMatch => "!~"
    AndAnd => "&&"
    OrOr => "||"
    Not => "!"
    Pipe => "|"
    Append => ">>"
    Invalid(msg) => "INVALID(\{msg})"
  }
}

///|
fn dump(src : String) -> String {
  let lex = Lexer::new(src)
  let buf = StringBuilder()
  while true {
    let token = lex.scan()
    if token.kind == Eof {
      break
    }
    buf.write_string(kind_tag(token.kind))
    buf.write_char(' ')
  }
  buf.to_string()
}

///|
test "keywords, identifiers, numbers, punctuation" {
  inspect(
    dump("BEGIN { x = 1.5e3; s = \"a\tb\" }"),
    content="BEGIN { ID(x) = NUM(1500) ; ID(s) = STR(a\tb) } ",
  )
}

///|
test "regex literal in operand position, division elsewhere" {
  inspect(
    dump("$0 ~ /ab[\\/]c/ ; x = a / b"),
    content="$ NUM(0) ~ RE(ab[/]c) ; ID(x) = ID(a) / ID(b) ",
  )
}

///|
test "slash after open paren starts a regex" {
  inspect(dump("if (/x/) print"), content="if ( RE(x) ) print ")
}

///|
test "comments and newlines" {
  inspect(dump("# c\nx=1\ny=2"), content="NL ID(x) = NUM(1) NL ID(y) = NUM(2) ")
}

///|
test "line continuation joins physical lines" {
  inspect(dump("x = 1 + \\\n2"), content="ID(x) = NUM(1) + NUM(2) ")
}

///|
test "string escapes" {
  inspect(dump("\"a\\n\\101\\q\""), content="STR(a\nAq) ")
}

///|
test "unterminated string reports invalid token" {
  inspect(dump("\"abc"), content="INVALID(non-terminated string) ")
}

///|
test "operators" {
  inspect(
    dump("i++ + --j; a >= b; c != d; e >> f; g && h || !i"),
    content="ID(i) ++ + -- ID(j) ; ID(a) >= ID(b) ; ID(c) != ID(d) ; ID(e) >> ID(f) ; ID(g) && ID(h) || ! ID(i) ",
  )
}

///|
test "assignment operators" {
  inspect(
    dump("a += 1; b -= 2; c *= 3; d /= 4; e %= 5; f ^= 6"),
    content="ID(a) += NUM(1) ; ID(b) -= NUM(2) ; ID(c) *= NUM(3) ; ID(d) /= NUM(4) ; ID(e) %= NUM(5) ; ID(f) ^= NUM(6) ",
  )
}

///|
test "numeric literal forms" {
  inspect(
    dump("0 .5 1. .25e2 3E-2"),
    content="NUM(0) NUM(0.5) NUM(1) NUM(25) NUM(0.03) ",
  )
}

///|
test "pattern action at start of program" {
  inspect(dump("/foo/ { print $1 }"), content="RE(foo) { print $ NUM(1) } ")
}

///|
test "adjacent offsets are exact" {
  let lex = Lexer::new("f(x) g (y)")
  let f = lex.scan()
  let lparen = lex.scan()
  inspect(f.start, content="0")
  inspect(f.end, content="1")
  inspect(lparen.start, content="1")
  let x_ident = lex.scan()
  let rparen = lex.scan()
  let ident_g = lex.scan()
  let lp2 = lex.scan()
  inspect(x_ident.start, content="2")
  inspect(rparen.start, content="3")
  inspect(ident_g.start, content="5")
  inspect(lp2.start, content="7")
}
