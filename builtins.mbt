///|
/// Built-in function implementations.
fn Interp::arg_num(
  self : Interp,
  args : Array[Expr],
  i : Int32,
) -> Double raise AwkError {
  if i < args.length() {
    self.eval(args[i]).to_num(radix=self.locale.radix)
  } else {
    0.0
  }
}

///|
fn Interp::arg_str(
  self : Interp,
  args : Array[Expr],
  i : Int32,
) -> String raise AwkError {
  if i < args.length() {
    self.eval(args[i]).to_str(self.convfmt(), radix=self.locale.radix)
  } else {
    ""
  }
}

///|
/// Argument 0 of a BLTIN function: omitted arguments evaluate to `$0`,
/// matching onetrueawk's `BLTIN '(' ')'` grammar production.
fn Interp::bltin_num(
  self : Interp,
  args : Array[Expr],
) -> Double raise AwkError {
  if args.length() > 0 {
    self.eval(args[0]).to_num(radix=self.locale.radix)
  } else {
    self.get_field(0).to_num(radix=self.locale.radix)
  }
}

///|
fn Interp::bltin_str(
  self : Interp,
  args : Array[Expr],
) -> String raise AwkError {
  if args.length() > 0 {
    self.eval(args[0]).to_str(self.convfmt(), radix=self.locale.radix)
  } else {
    self.get_field(0).to_str(self.convfmt(), radix=self.locale.radix)
  }
}

///|
/// C pow() with onetrueawk's errcheck policy: domain/range failures warn on
/// stderr and return 1.0 rather than aborting the program.
fn pow_checked(x : Double, y : Double) -> Double {
  let r = @math.pow(x, y)
  if !x.is_nan() && !y.is_nan() && x < 0.0 && y != y.floor() {
    eprintln("moonawk: warning: pow argument out of domain")
    1.0
  } else if x == 0.0 && y < 0.0 {
    eprintln("moonawk: warning: pow result out of range")
    1.0
  } else if !x.is_inf() &&
    !y.is_inf() &&
    (r.is_inf() || (x != 0.0 && r.abs() < 2.2250738585072014e-308)) {
    eprintln("moonawk: warning: pow result out of range")
    1.0
  } else {
    r
  }
}

///|
fn Interp::split_fields(
  self : Interp,
  text : String,
  sep : String,
  paragraph : Bool,
  regex_sep : Bool,
) -> Array[String] raise AwkError {
  let out : Array[String] = []
  let chars = text.to_array()
  let n = chars.length()
  if n == 0 {
    return out
  }
  if sep == " " && !regex_sep {
    let mut i = 0
    while i < n {
      while i < n && value_is_space(chars[i]) {
        i = i + 1
      }
      if i >= n {
        break
      }
      let start = i
      while i < n && !value_is_space(chars[i]) {
        i = i + 1
      }
      out.push(String::from_array(chars[start:i]))
    }
    return out
  }
  let sep_chars = sep.to_array()
  if sep_chars.length() == 0 {
    let mut i = 0
    while i < n {
      out.push(String::from_array(chars[i:i + 1]))
      i = i + 1
    }
    return out
  }
  if sep_chars.length() == 1 && !regex_sep {
    let c = sep_chars[0]
    // In paragraph mode (RS = "") newline is always a field separator.
    let split_nl = paragraph && c != '\n'
    let mut start = 0
    let mut i = 0
    while i < n {
      if chars[i] == c || (split_nl && chars[i] == '\n') {
        out.push(String::from_array(chars[start:i]))
        start = i + 1
      }
      i = i + 1
    }
    out.push(String::from_array(chars[start:n]))
    return out
  }
  let re = self.compile_regex(sep)
  let engine = re.engine_on(chars)
  let mut pos = 0
  while pos <= n {
    // onetrueawk's nematch() only accepts non-empty separator matches.
    let mut found = None
    let mut search = pos
    while search <= n {
      match re.find_in(engine, search) {
        Some((s, e)) =>
          if e > s {
            found = Some((s, e))
            break
          } else if s >= n {
            break
          } else {
            search = s + 1
          }
        None => break
      }
    }
    if paragraph {
      let mut k = pos
      while k < n && chars[k] != '\n' {
        k = k + 1
      }
      if k < n {
        found = match found {
          Some((s, e)) => if k <= s { Some((k, k + 1)) } else { Some((s, e)) }
          None => Some((k, k + 1))
        }
      }
    }
    match found {
      None => {
        out.push(String::from_array(chars[pos:n]))
        pos = n + 1
      }
      Some((s, e)) => {
        out.push(String::from_array(chars[pos:s]))
        pos = e
      }
    }
  }
  out
}

///|
fn Interp::call_builtin(
  self : Interp,
  name : String,
  args : Array[Expr],
) -> Value raise AwkError {
  match name {
    "length" => self.builtin_length(args)
    "substr" => self.builtin_substr(args)
    "index" => self.builtin_index(args)
    "split" => self.builtin_split(args)
    "sub" => self.builtin_sub(args, false)
    "gsub" => self.builtin_sub(args, true)
    "match" => self.builtin_match(args)
    "sprintf" => {
      let fmt = self.arg_str(args, 0)
      if format_has_positional_spec(fmt) {
        raise AwkError("'$' not permitted in awk formats")
      }
      let vals : Array[Value] = []
      let mut i = 1
      while i < args.length() {
        vals.push(self.eval(args[i]))
        i = i + 1
      }
      VStr(format_values(fmt, vals, self.convfmt(), radix=self.locale.radix))
    }
    "sin" => VNum(@math.sin(self.bltin_num(args)))
    "cos" => VNum(@math.cos(self.bltin_num(args)))
    "atan2" =>
      if args.length() < 2 {
        eprintln(
          "moonawk: warning: atan2 requires two arguments; returning 1.0",
        )
        VNum(1.0)
      } else {
        VNum(@math.atan2(self.bltin_num(args), self.arg_num(args, 1)))
      }
    "exp" => {
      let x = self.bltin_num(args)
      let r = @math.exp(x)
      if !x.is_inf() && (r.is_inf() || (x < 0.0 && r < 2.2250738585072014e-308)) {
        eprintln("moonawk: warning: exp result out of range")
        VNum(1.0)
      } else {
        VNum(r)
      }
    }
    "log" => {
      let x = self.bltin_num(args)
      if x < 0.0 {
        eprintln("moonawk: warning: log argument out of domain")
        VNum(1.0)
      } else if x == 0.0 {
        eprintln("moonawk: warning: log result out of range")
        VNum(1.0)
      } else {
        VNum(@math.ln(x))
      }
    }
    "sqrt" => {
      let x = self.bltin_num(args)
      if x < 0.0 {
        eprintln("moonawk: warning: sqrt argument out of domain")
        VNum(1.0)
      } else {
        VNum(x.sqrt())
      }
    }
    "int" => VNum(self.bltin_num(args).trunc())
    "rand" => VNum(self.next_rand())
    "srand" => VNum(self.set_seed(args))
    "tolower" =>
      VStr(ctype_convert_case(self.locale.ctype, self.bltin_str(args), false))
    "toupper" =>
      VStr(ctype_convert_case(self.locale.ctype, self.bltin_str(args), true))
    "system" => {
      let cmd = self.bltin_str(args)
      self.flush_stdout()
      self.flush_redirect_buffers()
      VNum(run_system_command(cmd, locale=self.locale).to_double())
    }
    "close" => {
      let target = self.arg_str(args, 0)
      VNum(self.close_target(target).to_double())
    }
    "fflush" => {
      let target = if args.length() > 0 { self.arg_str(args, 0) } else { "" }
      if target == "" {
        self.flush_all()
        VNum(0.0)
      } else if self.flush_target(target) {
        VNum(0.0)
      } else {
        VNum(-1.0)
      }
    }
    _ => raise AwkError("calling undefined function \{name}")
  }
}

///|
fn Interp::builtin_length(
  self : Interp,
  args : Array[Expr],
) -> Value raise AwkError {
  if args.length() == 0 {
    self.ensure_record()
    return VNum(self.record.to_array().length().to_double())
  }
  if args.length() > 1 {
    raise AwkError("length: too many arguments")
  }
  match args[0] {
    EVar(name) =>
      match self.known_array_name(name) {
        Some(_) => {
          let m = self.array_ref(name)
          let mut count = 0
          for _, _ in m {
            count = count + 1
          }
          VNum(count.to_double())
        }
        None => VNum(self.arg_str(args, 0).to_array().length().to_double())
      }
    _ => VNum(self.arg_str(args, 0).to_array().length().to_double())
  }
}

///|
fn Interp::builtin_substr(
  self : Interp,
  args : Array[Expr],
) -> Value raise AwkError {
  let chars = self.arg_str(args, 0).to_array()
  let k = (chars.length() + 1).to_double()
  // onetrueawk clamps the start into [1, len+1] without shifting the length,
  // then clamps the length into [0, len+1-start].
  let mut m = self.arg_num(args, 1).to_int64().to_double()
  if m <= 0.0 {
    m = 1.0
  } else if m > k {
    m = k
  }
  let mut n = if args.length() >= 3 {
    self.arg_num(args, 2).to_int64().to_double()
  } else {
    k - 1.0
  }
  if n < 0.0 {
    n = 0.0
  } else if n > k - m {
    n = k - m
  }
  let start = m.to_int() - 1
  let end = start + n.to_int()
  if start >= chars.length() || end <= start {
    return VStr("")
  }
  VStr(String::from_array(chars[start:end]))
}

///|
fn Interp::builtin_index(
  self : Interp,
  args : Array[Expr],
) -> Value raise AwkError {
  let s = self.arg_str(args, 0).to_array()
  let t = self.arg_str(args, 1).to_array()
  if t.length() == 0 {
    return VNum(if s.length() == 0 { 0.0 } else { 1.0 })
  }
  let mut i = 0
  while i + t.length() <= s.length() {
    let mut j = 0
    let mut ok = true
    while j < t.length() {
      if s[i + j] != t[j] {
        ok = false
        break
      }
      j = j + 1
    }
    if ok {
      return VNum((i + 1).to_double())
    }
    i = i + 1
  }
  VNum(0.0)
}

///|
fn Interp::builtin_split(
  self : Interp,
  args : Array[Expr],
) -> Value raise AwkError {
  if args.length() < 2 {
    raise AwkError("split needs at least two arguments")
  }
  let text = self.arg_str(args, 0)
  let dest = match args[1] {
    EVar(name) => name
    _ => raise AwkError("split: second argument must be an array")
  }
  let (sep, regex_sep) = if args.length() >= 3 {
    match args[2] {
      ERegex(src) => (src, true)
      _ => (self.arg_str(args, 2), false)
    }
  } else {
    (self.get_global_str("FS", " "), false)
  }
  let pieces = self.split_fields(text, sep, false, regex_sep)
  let m = self.array_ref(dest)
  clear_array(m)
  let mut i = 0
  while i < pieces.length() {
    m.set((i + 1).to_string(), v_input(pieces[i], radix=self.locale.radix))
    i = i + 1
  }
  VNum(pieces.length().to_double())
}

///|
fn expand_replacement(repl : String, matched : String) -> String {
  let cs = repl.to_array()
  let sb = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c == '\\' && i + 1 < cs.length() {
      let nxt = cs[i + 1]
      if nxt == '&' {
        sb.write_char('&')
      } else if nxt == '\\' {
        sb.write_char('\\')
      } else {
        sb.write_char('\\')
        sb.write_char(nxt)
      }
      i = i + 2
    } else if c == '&' {
      sb.write_string(matched)
      i = i + 1
    } else {
      sb.write_char(c)
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn substitute(
  text : String,
  re : Regex,
  repl : String,
  global : Bool,
) -> (String, Int32) {
  let chars = text.to_array()
  let n = chars.length()
  let engine = re.engine_on(chars)
  let sb = StringBuilder()
  let mut pos = 0
  let mut count = 0
  let mut after_nonempty = false
  let mut running = true
  while running && pos <= n {
    match re.find_in(engine, pos) {
      None => {
        sb.write_string(String::from_array(chars[pos:n]))
        running = false
      }
      Some((s, e)) => {
        if global && s == e && after_nonempty && s == pos {
          // An empty match right where the previous non-empty match ended
          // is skipped: advance past one character instead.
          if s < n {
            sb.write_char(chars[s])
            pos = s + 1
            after_nonempty = false
          } else {
            running = false
          }
          continue
        }
        sb.write_string(String::from_array(chars[pos:s]))
        let matched = String::from_array(chars[s:e])
        sb.write_string(expand_replacement(repl, matched))
        count = count + 1
        if !global {
          sb.write_string(String::from_array(chars[e:n]))
          running = false
        } else if e == s {
          if s < n {
            sb.write_char(chars[s])
            pos = s + 1
          } else {
            running = false
          }
        } else {
          pos = e
          after_nonempty = true
        }
      }
    }
  }
  (sb.to_string(), count)
}

///|
fn Interp::builtin_sub(
  self : Interp,
  args : Array[Expr],
  global : Bool,
) -> Value raise AwkError {
  let re = self.regex_of(args[0])
  let repl = self.arg_str(args, 1)
  let target : Expr = if args.length() >= 3 {
    args[2]
  } else {
    EField(ENum(0.0))
  }
  let lv = self.resolve_lvalue(target)
  let text = self.lvalue_get(lv).to_str(self.convfmt(), radix=self.locale.radix)
  let (new_text, count) = substitute(text, re, repl, global)
  if count > 0 {
    self.lvalue_set(lv, VStr(new_text))
  }
  VNum(count.to_double())
}

///|
fn Interp::builtin_match(
  self : Interp,
  args : Array[Expr],
) -> Value raise AwkError {
  let text = self.arg_str(args, 0)
  let re = self.regex_of(args[1])
  match re.find(text) {
    Some((s, e)) => {
      self.globals.set("RSTART", VNum((s + 1).to_double()))
      self.globals.set("RLENGTH", VNum((e - s).to_double()))
      VNum((s + 1).to_double())
    }
    None => {
      self.globals.set("RSTART", VNum(0.0))
      self.globals.set("RLENGTH", VNum(-1.0))
      VNum(0.0)
    }
  }
}

///|
fn mix64(z : UInt64) -> UInt64 {
  let a = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  let b = (a ^ (a >> 27)) * 0x94D049BB133111EBUL
  b ^ (b >> 31)
}

///|
fn Interp::next_rand(self : Interp) -> Double {
  let z = self.rng_state + 0x9E3779B97F4A7C15UL
  self.rng_state = z
  (mix64(z) >> 11).to_double() / 9007199254740992.0
}

///|
fn Interp::set_seed(self : Interp, args : Array[Expr]) -> Double raise AwkError {
  let prev = self.rand_seed
  let seed = if args.length() > 0 {
    self.eval(args[0]).to_num(radix=self.locale.radix)
  } else {
    // Like onetrueawk, srand() with no argument resets the seed to time(NULL).
    (@env.now() / 1000UL).to_double()
  }
  self.rand_seed = seed
  self.rng_state = mix64(seed.reinterpret_as_uint64())
  prev
}
