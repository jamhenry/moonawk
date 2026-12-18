///|
/// Hand-written lexer for POSIX AWK.
///
/// AWK makes `/` context sensitive: it starts a regex literal in operand
/// position and is division otherwise. The scanner tracks the previous
/// token category (`regex_ok`) and decides accordingly, which keeps the
/// parser free of lexer state machines.
pub struct Lexer {
  chars : Array[Char]
  mut pos : Int32
  mut line : Int32
  mut line_start : Int32
  mut regex_ok : Bool
  locale : Locale
}

///|
pub fn Lexer::new(source : String) -> Lexer {
  Lexer::new_locale(source, Locale::c_utf8())
}

///|
pub fn Lexer::new_locale(source : String, locale : Locale) -> Lexer {
  {
    chars: source.to_array(),
    pos: 0,
    line: 1,
    line_start: 0,
    regex_ok: true,
    locale,
  }
}

///|
fn is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn is_ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn is_ident_char(c : Char) -> Bool {
  is_ident_start(c) || is_digit(c)
}

///|
fn hex_value(c : Char) -> Int32 {
  if c >= '0' && c <= '9' {
    c.to_int() - 48
  } else if c >= 'a' && c <= 'f' {
    c.to_int() - 87
  } else if c >= 'A' && c <= 'F' {
    c.to_int() - 55
  } else {
    -1
  }
}

///|
fn keyword_kind(text : String) -> TokenKind? {
  match text {
    "BEGIN" => Some(KwBegin)
    "END" => Some(KwEnd)
    "function" => Some(KwFunction)
    "if" => Some(KwIf)
    "else" => Some(KwElse)
    "while" => Some(KwWhile)
    "for" => Some(KwFor)
    "do" => Some(KwDo)
    "break" => Some(KwBreak)
    "continue" => Some(KwContinue)
    "next" => Some(KwNext)
    "nextfile" => Some(KwNextFile)
    "exit" => Some(KwExit)
    "return" => Some(KwReturn)
    "delete" => Some(KwDelete)
    "in" => Some(KwIn)
    "getline" => Some(KwGetline)
    "print" => Some(KwPrint)
    "printf" => Some(KwPrintf)
    _ => None
  }
}

///|
/// Decides whether a regex literal may start after a token of this kind,
/// i.e. whether the next token sits in operand position.
fn kind_allows_regex(kind : TokenKind) -> Bool {
  match kind {
    Ident(_)
    | Number(_)
    | Str(_)
    | Regex(_)
    | RParen
    | RBracket
    | Incr
    | Decr
    | Dollar => false
    _ => true
  }
}

///|
fn Lexer::at_end(self : Lexer) -> Bool {
  self.pos >= self.chars.length()
}

///|
fn Lexer::peek(self : Lexer, offset : Int32) -> Char? {
  let i = self.pos + offset
  if i < self.chars.length() {
    Some(self.chars[i])
  } else {
    None
  }
}

///|
fn Lexer::emit(
  self : Lexer,
  kind : TokenKind,
  start : Int32,
  line : Int32,
  line_start : Int32,
) -> Token {
  self.regex_ok = kind_allows_regex(kind)
  { kind, line, col: start - line_start + 1, start, end: self.pos, }
}

///|
/// Reads the next token. The scanner skips blanks, comments and line
/// continuations; newlines are reported as `Newline` tokens.
pub fn Lexer::scan(self : Lexer) -> Token {
  while !self.at_end() {
    let c = self.chars[self.pos]
    if c == ' ' || c == '\t' || c == '\r' {
      self.pos = self.pos + 1
      continue
    }
    if c == '#' {
      while !self.at_end() && self.chars[self.pos] != '\n' {
        self.pos = self.pos + 1
      }
      continue
    }
    if c == '\\' {
      let mut skip = 1
      if self.peek(1) == Some('\r') {
        skip = 2
      }
      if self.peek(skip) == Some('\n') {
        self.pos = self.pos + skip + 1
        self.line = self.line + 1
        self.line_start = self.pos
        continue
      }
      break
    }
    if c == '\n' {
      let start = self.pos
      let tok_line = self.line
      let tok_col = start - self.line_start + 1
      self.pos = self.pos + 1
      self.line = self.line + 1
      self.line_start = self.pos
      self.regex_ok = true
      return {
        kind: Newline,
        line: tok_line,
        col: tok_col,
        start,
        end: self.pos,
      }
    }
    break
  }
  let start = self.pos
  let line = self.line
  let line_start = self.line_start
  if self.at_end() {
    return self.emit(Eof, start, line, line_start)
  }
  let c = self.chars[self.pos]
  match c {
    ',' => {
      self.pos = self.pos + 1
      self.emit(Comma, start, line, line_start)
    }
    ';' => {
      self.pos = self.pos + 1
      self.emit(Semicolon, start, line, line_start)
    }
    '{' => {
      self.pos = self.pos + 1
      self.emit(LBrace, start, line, line_start)
    }
    '}' => {
      self.pos = self.pos + 1
      self.emit(RBrace, start, line, line_start)
    }
    '(' => {
      self.pos = self.pos + 1
      self.emit(LParen, start, line, line_start)
    }
    ')' => {
      self.pos = self.pos + 1
      self.emit(RParen, start, line, line_start)
    }
    '[' => {
      self.pos = self.pos + 1
      self.emit(LBracket, start, line, line_start)
    }
    ']' => {
      self.pos = self.pos + 1
      self.emit(RBracket, start, line, line_start)
    }
    '?' => {
      self.pos = self.pos + 1
      self.emit(Question, start, line, line_start)
    }
    ':' => {
      self.pos = self.pos + 1
      self.emit(Colon, start, line, line_start)
    }
    '$' => {
      self.pos = self.pos + 1
      let mut p = self.pos
      while p < self.chars.length() &&
            (
              self.chars[p] == ' ' ||
              self.chars[p] == '\t' ||
              self.chars[p] == '\r'
            ) {
        p = p + 1
      }
      if p >= self.chars.length() {
        return self.emit(
          Invalid("unexpected end of input after $"),
          start,
          line,
          line_start,
        )
      }
      self.emit(Dollar, start, line, line_start)
    }
    '+' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('+') {
        self.pos = self.pos + 1
        self.emit(Incr, start, line, line_start)
      } else if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(AddAssign, start, line, line_start)
      } else {
        self.emit(Plus, start, line, line_start)
      }
    }
    '-' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('-') {
        self.pos = self.pos + 1
        self.emit(Decr, start, line, line_start)
      } else if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(SubAssign, start, line, line_start)
      } else {
        self.emit(Minus, start, line, line_start)
      }
    }
    '*' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('*') {
        self.pos = self.pos + 1
        if self.peek(0) == Some('=') {
          self.pos = self.pos + 1
          self.emit(PowAssign, start, line, line_start)
        } else {
          self.emit(Caret, start, line, line_start)
        }
      } else if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(MulAssign, start, line, line_start)
      } else {
        self.emit(Star, start, line, line_start)
      }
    }
    '%' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(ModAssign, start, line, line_start)
      } else {
        self.emit(Percent, start, line, line_start)
      }
    }
    '^' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(PowAssign, start, line, line_start)
      } else {
        self.emit(Caret, start, line, line_start)
      }
    }
    '=' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(EqOp, start, line, line_start)
      } else {
        self.emit(Assign, start, line, line_start)
      }
    }
    '!' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(NeOp, start, line, line_start)
      } else if self.peek(0) == Some('~') {
        self.pos = self.pos + 1
        self.emit(NotMatch, start, line, line_start)
      } else {
        self.emit(Not, start, line, line_start)
      }
    }
    '<' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(LeOp, start, line, line_start)
      } else {
        self.emit(LtOp, start, line, line_start)
      }
    }
    '>' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('=') {
        self.pos = self.pos + 1
        self.emit(GeOp, start, line, line_start)
      } else if self.peek(0) == Some('>') {
        self.pos = self.pos + 1
        self.emit(Append, start, line, line_start)
      } else {
        self.emit(GtOp, start, line, line_start)
      }
    }
    '&' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('&') {
        self.pos = self.pos + 1
        self.emit(AndAnd, start, line, line_start)
      } else {
        self.emit(Invalid("unexpected '&'"), start, line, line_start)
      }
    }
    '|' => {
      self.pos = self.pos + 1
      if self.peek(0) == Some('|') {
        self.pos = self.pos + 1
        self.emit(OrOr, start, line, line_start)
      } else {
        self.emit(Pipe, start, line, line_start)
      }
    }
    '~' => {
      self.pos = self.pos + 1
      self.emit(Match, start, line, line_start)
    }
    '/' =>
      if self.regex_ok {
        self.scan_regex(start, line, line_start)
      } else {
        self.pos = self.pos + 1
        if self.peek(0) == Some('=') {
          self.pos = self.pos + 1
          self.emit(DivAssign, start, line, line_start)
        } else {
          self.emit(Slash, start, line, line_start)
        }
      }
    '"' => self.scan_string(start, line, line_start)
    '.' =>
      if self.peek(1) is Some(d) && is_digit(d) {
        self.scan_number(start, line, line_start)
      } else {
        self.pos = self.pos + 1
        self.emit(Invalid("unexpected '.'"), start, line, line_start)
      }
    _ =>
      if is_digit(c) {
        self.scan_number(start, line, line_start)
      } else if is_ident_start(c) {
        self.scan_ident(start, line, line_start)
      } else {
        self.pos = self.pos + 1
        self.emit(
          Invalid("unexpected character '\{c}'"),
          start,
          line,
          line_start,
        )
      }
  }
}

///|
fn Lexer::scan_ident(
  self : Lexer,
  start : Int32,
  line : Int32,
  line_start : Int32,
) -> Token {
  while !self.at_end() && is_ident_char(self.chars[self.pos]) {
    self.pos = self.pos + 1
  }
  let text = String::from_array(self.chars[start:self.pos])
  match keyword_kind(text) {
    Some(kind) => self.emit(kind, start, line, line_start)
    None => self.emit(Ident(text), start, line, line_start)
  }
}

///|
fn Lexer::scan_number(
  self : Lexer,
  start : Int32,
  line : Int32,
  line_start : Int32,
) -> Token {
  while !self.at_end() && is_digit(self.chars[self.pos]) {
    self.pos = self.pos + 1
  }
  if !self.at_end() && self.chars[self.pos] == '.' {
    self.pos = self.pos + 1
    while !self.at_end() && is_digit(self.chars[self.pos]) {
      self.pos = self.pos + 1
    }
  }
  if !self.at_end() &&
    (self.chars[self.pos] == 'e' || self.chars[self.pos] == 'E') {
    let mut lookahead = self.pos + 1
    if lookahead < self.chars.length() &&
      (self.chars[lookahead] == '+' || self.chars[lookahead] == '-') {
      lookahead = lookahead + 1
    }
    if lookahead < self.chars.length() && is_digit(self.chars[lookahead]) {
      self.pos = lookahead
      while !self.at_end() && is_digit(self.chars[self.pos]) {
        self.pos = self.pos + 1
      }
    }
  }
  let text = String::from_array(self.chars[start:self.pos])
  self.emit(Number(decimal_value(text)), start, line, line_start)
}

///|
fn decimal_value(text : String) -> Double {
  let cs = text.to_array()
  let n = cs.length()
  let mut i = 0
  let mut value = 0.0
  while i < n && is_digit(cs[i]) {
    value = value * 10.0 + (cs[i].to_int() - 48).to_double()
    i = i + 1
  }
  if i < n && cs[i] == '.' {
    i = i + 1
    let mut scale = 0.1
    while i < n && is_digit(cs[i]) {
      value = value + (cs[i].to_int() - 48).to_double() * scale
      scale = scale * 0.1
      i = i + 1
    }
  }
  if i < n && (cs[i] == 'e' || cs[i] == 'E') {
    i = i + 1
    let mut negative = false
    if i < n && (cs[i] == '+' || cs[i] == '-') {
      negative = cs[i] == '-'
      i = i + 1
    }
    let mut exponent = 0
    while i < n && is_digit(cs[i]) {
      exponent = exponent * 10 + (cs[i].to_int() - 48)
      i = i + 1
    }
    while exponent > 0 {
      if negative {
        value = value / 10.0
      } else {
        value = value * 10.0
      }
      exponent = exponent - 1
    }
  }
  value
}

///|
fn Lexer::scan_string(
  self : Lexer,
  start : Int32,
  line : Int32,
  line_start : Int32,
) -> Token {
  self.pos = self.pos + 1 // opening quote
  let bs : Array[Byte] = []
  while !self.at_end() {
    let c = self.chars[self.pos]
    self.pos = self.pos + 1
    if c == '"' {
      // onetrueawk builds the literal as raw bytes, so escapes combine with
      // each other and with literal UTF-8 text; a NUL truncates the result.
      return self.emit(
        Str(truncate_at_nul(self.locale.decode(Bytes::from_array(bs)))),
        start,
        line,
        line_start,
      )
    }
    if c == '\n' {
      self.line = self.line + 1
      self.line_start = self.pos
      return self.emit(Invalid("newline in string"), start, line, line_start)
    }
    if c == '\\' {
      if self.at_end() {
        break
      }
      let esc = self.chars[self.pos]
      self.pos = self.pos + 1
      match esc {
        'n' => bs.push((10).to_byte())
        't' => bs.push((9).to_byte())
        'r' => bs.push((13).to_byte())
        'b' => bs.push((8).to_byte())
        'f' => bs.push((12).to_byte())
        'v' => bs.push((11).to_byte())
        'a' => bs.push((7).to_byte())
        '"' => bs.push((34).to_byte())
        '\\' => bs.push((92).to_byte())
        '/' => bs.push((47).to_byte())
        '0'..<='7' => {
          let mut code = esc.to_int() - 48
          let mut k = 1
          while k < 3 && !self.at_end() {
            let d = self.chars[self.pos]
            if d >= '0' && d <= '7' {
              code = code * 8 + (d.to_int() - 48)
              self.pos = self.pos + 1
              k = k + 1
            } else {
              break
            }
          }
          bs.push((code & 255).to_byte())
        }
        'x' =>
          if !self.at_end() && hex_value(self.chars[self.pos]) >= 0 {
            let mut code = 0
            let mut k = 0
            while k < 2 && !self.at_end() {
              let d = hex_value(self.chars[self.pos])
              if d < 0 {
                break
              }
              code = code * 16 + d
              self.pos = self.pos + 1
              k = k + 1
            }
            bs.push((code & 255).to_byte())
          } else {
            bs.push((120).to_byte())
          }
        'u' => {
          let mut code = 0
          let mut k = 0
          while k < 8 && !self.at_end() {
            let d = hex_value(self.chars[self.pos])
            if d < 0 {
              break
            }
            code = code * 16 + d
            self.pos = self.pos + 1
            k = k + 1
          }
          push_runetochar(bs, code)
        }
        '\n' => {
          self.line = self.line + 1
          self.line_start = self.pos
        }
        _ => locale_push_char_bytes(bs, self.locale, esc.to_int())
      }
    } else {
      locale_push_char_bytes(bs, self.locale, c.to_int())
    }
  }
  self.emit(Invalid("non-terminated string"), start, line, line_start)
}

///|
fn truncate_at_nul(s : String) -> String {
  let cs = s.to_array()
  let mut i = 0
  while i < cs.length() && cs[i] != '\u{0}' {
    i = i + 1
  }
  if i == cs.length() {
    s
  } else {
    String::from_array(cs[0:i])
  }
}

///|
fn Lexer::scan_regex(
  self : Lexer,
  start : Int32,
  line : Int32,
  line_start : Int32,
) -> Token {
  self.pos = self.pos + 1 // opening slash
  let buf = StringBuilder()
  while !self.at_end() {
    let c = self.chars[self.pos]
    if c == '/' {
      self.pos = self.pos + 1
      return self.emit(Regex(buf.to_string()), start, line, line_start)
    }
    if c == '\n' {
      self.line = self.line + 1
      self.line_start = self.pos + 1
      self.pos = self.pos + 1
      return self.emit(
        Invalid("newline in regular expression"),
        start,
        line,
        line_start,
      )
    }
    self.pos = self.pos + 1
    if c == '\\' {
      if self.at_end() {
        break
      }
      let esc = self.chars[self.pos]
      self.pos = self.pos + 1
      if esc == '/' {
        buf.write_char('/')
      } else if esc == '\n' {
        self.line = self.line + 1
        self.line_start = self.pos
      } else {
        buf.write_char('\\')
        buf.write_char(esc)
      }
    } else {
      buf.write_char(c)
    }
  }
  self.emit(
    Invalid("non-terminated regular expression"),
    start,
    line,
    line_start,
  )
}
