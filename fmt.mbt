///|
/// printf-style formatting for AWK: supports the conversions required by
/// POSIX (d i o x X u c s e E f g G %) with C padding and precision flags.
/// The same engine serves CONVFMT/OFMT number-to-string conversion.
fn fmt_char_is_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn pow10_double(prec : Int32) -> Double {
  let mut p = 1.0
  let mut i = 0
  while i < prec {
    p = p * 10.0
    i = i + 1
  }
  while i > prec {
    p = p / 10.0
    i = i - 1
  }
  p
}

///|
/// Rounds to the nearest integer, ties to even, matching C printf.
fn round_half_even(x : Double) -> Double {
  let fl = x.floor()
  let diff = x - fl
  if diff > 0.5 {
    fl + 1.0
  } else if diff < 0.5 {
    fl
  } else if fl / 2.0 == (fl / 2.0).floor() {
    fl
  } else {
    fl + 1.0
  }
}

///|
fn pad_string(
  prefix : String,
  body : String,
  width : Int32,
  left : Bool,
  zero : Bool,
) -> String {
  let total = prefix.to_array().length() + body.to_array().length()
  let pad = width - total
  let sb = StringBuilder()
  if pad <= 0 {
    sb.write_string(prefix)
    sb.write_string(body)
  } else if left {
    sb.write_string(prefix)
    sb.write_string(body)
    let mut i = 0
    while i < pad {
      sb.write_char(' ')
      i = i + 1
    }
  } else if zero {
    sb.write_string(prefix)
    let mut i = 0
    while i < pad {
      sb.write_char('0')
      i = i + 1
    }
    sb.write_string(body)
  } else {
    let mut i = 0
    while i < pad {
      sb.write_char(' ')
      i = i + 1
    }
    sb.write_string(prefix)
    sb.write_string(body)
  }
  sb.to_string()
}

///|
/// Fixed-point digits (no sign) with `prec` fraction digits.
fn fixed_digits(absn : Double, prec : Int32) -> String {
  let scaled = absn * pow10_double(prec)
  if scaled > 9.0e18 {
    let sb = StringBuilder()
    sb.write_string(absn.to_int64().to_string())
    if prec > 0 {
      sb.write_char('.')
      let mut i = 0
      while i < prec {
        sb.write_char('0')
        i = i + 1
      }
    }
    return sb.to_string()
  }
  let mut ds = round_half_even(scaled).to_int64().to_string()
  if prec > 0 {
    while ds.to_array().length() <= prec {
      ds = "0" + ds
    }
    let arr = ds.to_array()
    let split = arr.length() - prec
    String::from_array(arr[0:split]) + "." + String::from_array(arr[split:])
  } else {
    ds
  }
}

///|
fn decimal_exponent(absn : Double) -> Int32 {
  let mut e = 0
  let mut m = absn
  while m >= 10.0 {
    m = m / 10.0
    e = e + 1
  }
  while m < 1.0 && m > 0.0 {
    m = m * 10.0
    e = e - 1
  }
  e
}

///|
/// Mantissa digits and exponent for scientific notation.
fn exp_parts(absn : Double, prec : Int32) -> (String, Int32) {
  if absn == 0.0 {
    let sb = StringBuilder()
    sb.write_char('0')
    if prec > 0 {
      sb.write_char('.')
      let mut i = 0
      while i < prec {
        sb.write_char('0')
        i = i + 1
      }
    }
    (sb.to_string(), 0)
  } else {
    let mut e = decimal_exponent(absn)
    let m = absn / pow10_double(e)
    let mut r = round_half_even(m * pow10_double(prec))
    if r >= pow10_double(prec + 1) {
      r = round_half_even(r / 10.0)
      e = e + 1
    }
    let mut ds = r.to_int64().to_string()
    while ds.to_array().length() < prec + 1 {
      ds = "0" + ds
    }
    let arr = ds.to_array()
    let int_part = String::from_array(arr[0:1])
    if prec > 0 {
      (int_part + "." + String::from_array(arr[1:]), e)
    } else {
      (int_part, e)
    }
  }
}

///|
fn exp_suffix(e : Int32, upper : Bool) -> String {
  let letter = if upper { "E" } else { "e" }
  let sign = if e < 0 { "-" } else { "+" }
  let a = if e < 0 { -e } else { e }
  let ds = a.to_string()
  let padded = if a < 10 { "0" + ds } else { ds }
  letter + sign + padded
}

///|
fn strip_zeros(ds : String) -> String {
  let arr = ds.to_array()
  let mut end = arr.length()
  let mut has_point = false
  let mut i = 0
  while i < arr.length() {
    if arr[i] == '.' {
      has_point = true
    }
    i = i + 1
  }
  if !has_point {
    return ds
  }
  while end > 1 && arr[end - 1] == '0' {
    end = end - 1
  }
  if end > 1 && arr[end - 1] == '.' {
    end = end - 1
  }
  String::from_array(arr[0:end])
}

///|
fn count_int_digits(ds : String) -> Int32 {
  let arr = ds.to_array()
  let mut i = 0
  while i < arr.length() && arr[i] != '.' {
    i = i + 1
  }
  i
}

///|
/// %g: significant-digit precision with C's fixed/exponential switch.
fn format_general(
  absn : Double,
  prec : Int32,
  alt : Bool,
  upper : Bool,
) -> String {
  let p = if prec < 1 { 1 } else { prec }
  if absn == 0.0 {
    if alt {
      let sb = StringBuilder()
      sb.write_char('0')
      if p > 1 {
        sb.write_char('.')
        let mut i = 1
        while i < p {
          sb.write_char('0')
          i = i + 1
        }
      }
      sb.to_string()
    } else {
      "0"
    }
  } else if absn.is_nan() || absn.is_inf() {
    ""
  } else {
    let e0 = decimal_exponent(absn)
    if e0 < -4 || e0 >= p {
      let (mant, e) = exp_parts(absn, p - 1)
      let body = if alt { mant } else { strip_zeros(mant) }
      body + exp_suffix(e, upper)
    } else {
      let fprec = p - 1 - e0
      let raw = fixed_digits(absn, if fprec > 0 { fprec } else { 0 })
      if e0 >= 0 && count_int_digits(raw) > p {
        let (mant, e) = exp_parts(absn, p - 1)
        let body = if alt { mant } else { strip_zeros(mant) }
        body + exp_suffix(e, upper)
      } else if alt {
        raw
      } else {
        strip_zeros(raw)
      }
    }
  }
}

///|
fn unsigned_radix(u : UInt64, radix : UInt64, upper : Bool) -> String {
  if u == 0 {
    return "0"
  }
  let digits = if upper { "0123456789ABCDEF" } else { "0123456789abcdef" }
  let table = digits.to_array()
  let stack : Array[Char] = []
  let mut x = u
  while x > 0 {
    let d = (x % radix).to_int()
    stack.push(table[d])
    x = x / radix
  }
  let out = StringBuilder()
  let mut i = stack.length() - 1
  while i >= 0 {
    out.write_char(stack[i])
    i = i - 1
  }
  out.to_string()
}

///|
fn hex_val_char(d : Int32, upper : Bool) -> Char {
  if d < 10 {
    ('0'.to_int() + d).unsafe_to_char()
  } else if upper {
    ('A'.to_int() + d - 10).unsafe_to_char()
  } else {
    ('a'.to_int() + d - 10).unsafe_to_char()
  }
}

///|
/// %a / %A: C99 hexadecimal floating point, e.g. 42 -> "0x1.5p+5".
fn format_hex_float(
  absn : Double,
  prec : Int32,
  alt : Bool,
  upper : Bool,
) -> String {
  let prefix = if upper { "0X" } else { "0x" }
  let pchar = if upper { 'P' } else { 'p' }
  let mut expv = 0
  let mut m = absn
  if m != 0.0 {
    while m >= 2.0 {
      m = m / 2.0
      expv = expv + 1
    }
    while m < 1.0 {
      m = m * 2.0
      expv = expv - 1
    }
  }
  let mut lead = if m != 0.0 { 1 } else { 0 }
  let mut frac = m - lead.to_double()
  let ds : Array[Int32] = []
  let want = if prec < 0 { 13 } else { prec }
  let mut k = 0
  while k < want {
    frac = frac * 16.0
    let dv = frac.to_int()
    ds.push(dv)
    frac = frac - dv.to_double()
    k = k + 1
  }
  if prec >= 0 {
    let nd = (frac * 16.0).to_int()
    if nd >= 8 {
      let mut j = ds.length() - 1
      let mut carry = 1
      while j >= 0 && carry > 0 {
        let v = ds[j] + carry
        ds[j] = v % 16
        carry = v / 16
        j = j - 1
      }
      if carry > 0 {
        lead = 1
        expv = expv + 1
      }
    }
  } else {
    while ds.length() > 0 && ds[ds.length() - 1] == 0 {
      let _ = ds.pop()
    }
  }
  let sb = StringBuilder()
  sb.write_string(prefix)
  sb.write_char(hex_val_char(lead, upper))
  if ds.length() > 0 || alt {
    sb.write_char('.')
  }
  let mut i = 0
  while i < ds.length() {
    sb.write_char(hex_val_char(ds[i], upper))
    i = i + 1
  }
  sb.write_char(pchar)
  if expv >= 0 {
    sb.write_char('+')
  } else {
    sb.write_char('-')
    expv = -expv
  }
  sb.write_string(expv.to_string())
  sb.to_string()
}

///|
/// UTF-8 encoding of a code point, one byte per character: the interpreter
/// keeps strings byte-transparent, so a character here is an output byte.
fn utf8_bytes_string(code : Int32) -> String {
  let sb = StringBuilder()
  if code <= 0x7F {
    sb.write_char(code.unsafe_to_char())
  } else if code <= 0x7FF {
    sb.write_char((0xC0 | (code >> 6)).unsafe_to_char())
    sb.write_char((0x80 | (code & 0x3F)).unsafe_to_char())
  } else if code <= 0xFFFF {
    sb.write_char((0xE0 | (code >> 12)).unsafe_to_char())
    sb.write_char((0x80 | ((code >> 6) & 0x3F)).unsafe_to_char())
    sb.write_char((0x80 | (code & 0x3F)).unsafe_to_char())
  } else {
    sb.write_char((0xF0 | (code >> 18)).unsafe_to_char())
    sb.write_char((0x80 | ((code >> 12) & 0x3F)).unsafe_to_char())
    sb.write_char((0x80 | ((code >> 6) & 0x3F)).unsafe_to_char())
    sb.write_char((0x80 | (code & 0x3F)).unsafe_to_char())
  }
  sb.to_string()
}

///|
/// onetrueawk in a UTF-8 locale prints a numeric %c argument below 128 as
/// one byte and otherwise as the encoding of that code point (U+FFFD when
/// the value is not a code point).
fn numeric_char_text(v : Int32) -> String {
  if v < 0 {
    (v & 255).unsafe_to_char().to_string()
  } else if v < 0x80 {
    v.unsafe_to_char().to_string()
  } else if v <= 0x10FFFF {
    utf8_bytes_string(v)
  } else {
    "\u{EF}\u{BF}\u{BD}"
  }
}

///|
/// True when the format uses a positional specifier such as %2$s anywhere
/// between `%` and the conversion letter.
pub fn format_has_positional_spec(fmt : String) -> Bool {
  let cs = fmt.to_array()
  let n = cs.length()
  let mut i = 0
  while i < n {
    if cs[i] != '%' {
      i = i + 1
      continue
    }
    i = i + 1
    if i < n && cs[i] == '%' {
      i = i + 1
      continue
    }
    while i < n {
      let c = cs[i]
      if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') {
        break
      }
      if c == '$' {
        return true
      }
      i = i + 1
    }
    i = i + 1
  }
  false
}

///|
/// Formats `args` with a printf format string, AWK style.
pub fn format_values(
  fmt : String,
  args : Array[Value],
  convfmt : String,
) -> String {
  let cs = fmt.to_array()
  let n = cs.length()
  let out = StringBuilder()
  let mut i = 0
  let mut ai = 0
  while i < n {
    let c = cs[i]
    if c != '%' {
      out.write_char(c)
      i = i + 1
      continue
    }
    i = i + 1
    if i < n && cs[i] == '%' {
      out.write_char('%')
      i = i + 1
      continue
    }
    let mut left = false
    let mut plus = false
    let mut space = false
    let mut zero = false
    let mut alt = false
    let mut scanning = true
    while scanning && i < n {
      let f = cs[i]
      if f == '-' {
        left = true
        i = i + 1
      } else if f == '+' {
        plus = true
        i = i + 1
      } else if f == ' ' {
        space = true
        i = i + 1
      } else if f == '0' {
        zero = true
        i = i + 1
      } else if f == '#' {
        alt = true
        i = i + 1
      } else {
        scanning = false
      }
    }
    let mut width = 0
    if i < n && cs[i] == '*' {
      i = i + 1
      let w = if ai < args.length() { args[ai].to_num().to_int64() } else { 0L }
      if ai < args.length() {
        ai = ai + 1
      }
      if w < 0L {
        left = true
        width = (-w).to_int()
      } else {
        width = w.to_int()
      }
    } else {
      while i < n && fmt_char_is_digit(cs[i]) {
        width = width * 10 + (cs[i].to_int() - 48)
        i = i + 1
      }
    }
    let mut prec = -1
    if i < n && cs[i] == '.' {
      i = i + 1
      prec = 0
      if i < n && cs[i] == '*' {
        i = i + 1
        let p = if ai < args.length() {
          args[ai].to_num().to_int64()
        } else {
          0L
        }
        if ai < args.length() {
          ai = ai + 1
        }
        if p < 0L {
          prec = -1
        } else {
          prec = p.to_int()
        }
      } else {
        while i < n && fmt_char_is_digit(cs[i]) {
          prec = prec * 10 + (cs[i].to_int() - 48)
          i = i + 1
        }
      }
    }
    // onetrueawk drops the length modifiers before handing the spec to C,
    // so %ld, %hhd and friends all behave like the plain conversion.
    while i < n {
      let m = cs[i]
      if m == 'h' ||
        m == 'j' ||
        m == 'L' ||
        m == 'l' ||
        m == 'q' ||
        m == 't' ||
        m == 'z' {
        i = i + 1
      } else {
        break
      }
    }
    let spec = if i < n { cs[i] } else { '%' }
    if i < n {
      i = i + 1
    }
    let arg = if ai < args.length() { args[ai] } else { VUninit }
    if ai < args.length() {
      ai = ai + 1
    }
    match spec {
      'd' | 'i' => {
        let iv = arg.to_num().to_int64()
        let mut digits = if iv < 0 { (-iv).to_string() } else { iv.to_string() }
        if prec >= 0 {
          if prec == 0 && iv == 0 {
            digits = ""
          }
          while digits.to_array().length() < prec {
            digits = "0" + digits
          }
        }
        let sign = if iv < 0 {
          "-"
        } else if plus {
          "+"
        } else if space {
          " "
        } else {
          ""
        }
        out.write_string(
          pad_string(sign, digits, width, left, zero && prec < 0),
        )
      }
      'o' | 'x' | 'X' | 'u' => {
        let u = arg.to_num().to_int64().reinterpret_as_uint64()
        let mut prefix = ""
        let mut digits = if spec == 'u' {
          u.to_string()
        } else if spec == 'o' {
          unsigned_radix(u, 8UL, false)
        } else {
          unsigned_radix(u, 16UL, spec == 'X')
        }
        if alt && spec == 'o' && digits.to_array()[0] != '0' {
          prefix = "0"
        }
        if alt && (spec == 'x' || spec == 'X') && u != 0UL {
          prefix = if spec == 'X' { "0X" } else { "0x" }
        }
        if prec >= 0 {
          while digits.to_array().length() < prec {
            digits = "0" + digits
          }
        }
        out.write_string(
          pad_string(prefix, digits, width, left, zero && prec < 0),
        )
      }
      'e' | 'E' | 'f' | 'F' | 'g' | 'G' | 'a' | 'A' => {
        let d = arg.to_num()
        let prec0 = if prec < 0 { 6 } else { prec }
        let upper = spec == 'E' || spec == 'F' || spec == 'G' || spec == 'A'
        if d.is_nan() {
          let body = if upper { "NAN" } else { "nan" }
          out.write_string(pad_string("", body, width, left, false))
        } else if d.is_inf() {
          let body = if upper { "INF" } else { "inf" }
          let sign = if d < 0.0 {
            "-"
          } else if plus {
            "+"
          } else if space {
            " "
          } else {
            ""
          }
          out.write_string(pad_string(sign, body, width, left, false))
        } else {
          let negative = d < 0.0 || (d == 0.0 && 1.0 / d < 0.0)
          let a = d.abs()
          let body = match spec {
            'f' | 'F' => fixed_digits(a, prec0)
            'e' | 'E' => {
              let (mant, e) = exp_parts(a, prec0)
              mant + exp_suffix(e, upper)
            }
            'a' | 'A' => format_hex_float(a, prec, alt, upper)
            _ => format_general(a, prec0, alt, upper)
          }
          let sign = if negative {
            "-"
          } else if plus {
            "+"
          } else if space {
            " "
          } else {
            ""
          }
          out.write_string(pad_string(sign, body, width, left, zero))
        }
      }
      'c' => {
        let body = match arg {
          // Numeric-looking input ($1 etc.) is a number to %c, not a string.
          VNum(_) | VStrnum(_) => numeric_char_text(arg.to_num().to_int())
          // A string %c goes through snprintf in awk, so an empty string
          // (or a leading NUL) contributes nothing at all.
          VStr(s) => {
            let arr = s.to_array()
            if arr.length() > 0 && arr[0] != '\u{0}' {
              String::from_array(arr[0:1])
            } else {
              ""
            }
          }
          VUninit => ""
        }
        out.write_string(pad_string("", body, width, left, false))
      }
      's' => {
        let mut body = arg.to_str(convfmt)
        if prec >= 0 {
          let arr = body.to_array()
          if arr.length() > prec {
            body = String::from_array(arr[0:prec])
          }
        }
        out.write_string(pad_string("", body, width, left, false))
      }
      _ => {
        out.write_char('%')
        out.write_char(spec)
      }
    }
  }
  out.to_string()
}

///|
/// Formats one number through a format such as CONVFMT.
pub fn format_double(n : Double, fmt : String) -> String {
  let f = if fmt.length() == 0 { "%.6g" } else { fmt }
  format_values(f, [VNum(n)], "%.6g")
}

///|
/// Number to string conversion with AWK's integral-value shortcut.
pub fn format_number(n : Double, fmt : String) -> String {
  if n.is_nan() {
    "nan"
  } else if n.is_inf() {
    if n > 0.0 {
      "inf"
    } else {
      "-inf"
    }
  } else if n == n.floor() && n.abs() < 9.0e18 {
    n.to_int64().to_string()
  } else {
    format_double(n, fmt)
  }
}
