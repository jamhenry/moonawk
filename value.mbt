///|
/// Runtime value of an AWK expression.
///
/// AWK distinguishes numbers, strings, and "numeric strings" (strnum):
/// text that came from input and looks like a number. The distinction
/// decides comparison and truthiness, so it is part of the representation
/// instead of a flag on a string wrapper.
#derive(Eq, @debug.Debug)
pub(all) enum Value {
  VUninit
  VNum(Double)
  VStr(String)
  VStrnum(String)
}

///|
pub fn v_num(n : Double) -> Value {
  VNum(n)
}

///|
pub fn v_str(s : String) -> Value {
  VStr(s)
}

///|
/// Wraps text that came from input: strnum when it looks numeric.
pub fn v_input(s : String, radix~ : Char = '.') -> Value {
  if looks_numeric(s, radix~) {
    VStrnum(s)
  } else {
    VStr(s)
  }
}

///|
fn value_is_space(c : Char) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == '\u{B}' ||
  c == '\u{C}'
}

///|
fn char_is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
/// True when the whole string (surrounding blanks allowed) matches the
/// POSIX numeric-string grammar. Both the period and the locale radix
/// character are accepted as the decimal separator.
pub fn looks_numeric(s : String, radix~ : Char = '.') -> Bool {
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n && value_is_space(cs[i]) {
    i = i + 1
  }
  let token_start = i
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let mut digits = 0
  while i < n && char_is_digit(cs[i]) {
    digits = digits + 1
    i = i + 1
  }
  if i < n && (cs[i] == '.' || cs[i] == radix) {
    i = i + 1
    while i < n && char_is_digit(cs[i]) {
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 {
    return false
  }
  if i < n && (cs[i] == 'e' || cs[i] == 'E') {
    let mut j = i + 1
    if j < n && (cs[j] == '+' || cs[j] == '-') {
      j = j + 1
    }
    let mut exp_digits = 0
    while j < n && char_is_digit(cs[j]) {
      exp_digits = exp_digits + 1
      j = j + 1
    }
    if exp_digits == 0 {
      return false
    }
    i = j
  }
  let token_end = i
  while i < n && value_is_space(cs[i]) {
    i = i + 1
  }
  if i != n {
    return false
  }
  // onetrueawk's is_valid_number() rejects strings whose strtod conversion
  // overflows (ERANGE): a field like "2e1000" is not a numeric string and
  // compares as plain text.
  parse_decimal_range(cs, token_start, token_end, radix) is Some(_)
}

///|
fn parse_decimal_range(
  cs : Array[Char],
  start : Int32,
  end : Int32,
  radix : Char,
) -> Double? {
  let buf : Array[Char] = []
  for i in start..<end {
    let c = cs[i]
    if radix != '.' && c == radix {
      buf.push('.')
    } else {
      buf.push(c)
    }
  }
  let text = String::from_array(buf)
  let v = @string.parse_double(text) catch { _ => return None }
  if v.is_inf() {
    None
  } else {
    Some(v)
  }
}

///|
/// Numeric value of the longest numeric prefix, like strtod: leading blanks
/// and a trailing exponent are accepted; no digits yields 0, and an
/// overflowing magnitude converts to 0 like onetrueawk's getfval() on ERANGE.
pub fn parse_num_prefix(s : String, radix~ : Char = '.') -> Double {
  let cs = s.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n && value_is_space(cs[i]) {
    i = i + 1
  }
  let start = i
  if i < n && (cs[i] == '+' || cs[i] == '-') {
    i = i + 1
  }
  let mut digits = 0
  while i < n && char_is_digit(cs[i]) {
    digits = digits + 1
    i = i + 1
  }
  if i < n && (cs[i] == '.' || cs[i] == radix) {
    i = i + 1
    while i < n && char_is_digit(cs[i]) {
      digits = digits + 1
      i = i + 1
    }
  }
  if digits == 0 {
    return 0.0
  }
  if i < n && (cs[i] == 'e' || cs[i] == 'E') {
    let mut j = i + 1
    if j < n && (cs[j] == '+' || cs[j] == '-') {
      j = j + 1
    }
    let mut exp_digits = 0
    while j < n && char_is_digit(cs[j]) {
      exp_digits = exp_digits + 1
      j = j + 1
    }
    if exp_digits > 0 {
      i = j
    }
  }
  match parse_decimal_range(cs, start, i, radix) {
    Some(v) => v
    None => 0.0
  }
}

///|
pub fn Value::to_num(self : Value, radix~ : Char = '.') -> Double {
  match self {
    VUninit => 0.0
    VNum(n) => n
    VStr(s) | VStrnum(s) => parse_num_prefix(s, radix~)
  }
}

///|
/// String conversion using CONVFMT (or OFMT for print); integral numbers
/// bypass the format and print as integers.
pub fn Value::to_str(
  self : Value,
  convfmt : String,
  radix~ : Char = '.',
) -> String {
  match self {
    VUninit => ""
    VNum(n) => format_number(n, convfmt, radix~)
    VStr(s) | VStrnum(s) => s
  }
}

///|
pub fn Value::to_str_default(self : Value, radix~ : Char = '.') -> String {
  self.to_str("%.6g", radix~)
}

///|
pub fn Value::is_pure_str(self : Value) -> Bool {
  match self {
    VStr(_) => true
    _ => false
  }
}

///|
/// AWK truth: pure strings are true when non-empty, everything else is
/// judged by its numeric value (so an input field "0" is false).
pub fn Value::is_true(self : Value, radix~ : Char = '.') -> Bool {
  match self {
    VUninit => false
    VNum(n) => n != 0.0
    VStrnum(s) => parse_num_prefix(s, radix~) != 0.0
    VStr(s) => s.length() != 0
  }
}

///|
/// Byte-ordered string comparison; core's String Compare uses shortlex
/// order, which does not match awk.
pub fn strcmp_lex(a : String, b : String) -> Int32 {
  let x = a.to_array()
  let y = b.to_array()
  let n = if x.length() < y.length() { x.length() } else { y.length() }
  let mut i = 0
  while i < n {
    if x[i] < y[i] {
      return -1
    }
    if x[i] > y[i] {
      return 1
    }
    i = i + 1
  }
  if x.length() < y.length() {
    -1
  } else if x.length() > y.length() {
    1
  } else {
    0
  }
}

///|
/// Comparison with POSIX coercion: string comparison when either side is a
/// pure string, numeric comparison otherwise.
pub fn Value::cmp(self : Value, other : Value) -> Int32 {
  match (self, other) {
    (VStr(_), _) | (_, VStr(_)) =>
      strcmp_lex(self.to_str_default(), other.to_str_default())
    _ => {
      let a = self.to_num()
      let b = other.to_num()
      if a < b {
        -1
      } else if a > b {
        1
      } else {
        0
      }
    }
  }
}

///|
/// Locale-aware comparison: numeric strings use the locale radix for
/// conversion, string comparison uses the locale collation order, and
/// numeric-to-string coercion uses the locale radix.
fn Value::cmp_locale(
  self : Value,
  other : Value,
  locale : Locale,
  convfmt~ : String = "%.6g",
) -> Int32 {
  match (self, other) {
    (VStr(_), _) | (_, VStr(_)) =>
      collate_compare(
        locale.collate,
        self.to_str(convfmt, radix=locale.radix),
        other.to_str(convfmt, radix=locale.radix),
      )
    _ => {
      let a = self.to_num(radix=locale.radix)
      let b = other.to_num(radix=locale.radix)
      if a < b {
        -1
      } else if a > b {
        1
      } else {
        0
      }
    }
  }
}
