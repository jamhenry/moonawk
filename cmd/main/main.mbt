///|
fn print_usage() -> Unit {
  println("moonawk \{@lib.version()} - POSIX AWK interpreter in MoonBit")
  println("")
  println("Usage:")
  println("  moonawk [options] 'program' [file ...]")
  println("  moonawk [options] -f program.awk [file ...]")
  println("")
  println("Options:")
  println("  -f FILE       read the AWK program from FILE")
  println("  -F FS         set the field separator before execution")
  println("  -v VAR=VALUE  set an AWK variable before execution")
  println("  -h, --help    show this help")
  println("  -V, --version show the version")
}

///|
fn usage_error(msg : String) -> Unit {
  eprintln("moonawk: \{msg}")
  eprintln("Try 'moonawk --help' for more information.")
  @env.exit(2)
}

///|
fn slice_bytes(b : Bytes, start : Int32, end : Int32) -> Bytes {
  let out : Array[Byte] = []
  let mut i = start
  while i < end {
    out.push(b[i])
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
/// Decodes backslash escapes in a raw command-line argument (`-F`, `-v`)
/// and interprets the resulting bytes with the locale codec.
fn unescape(raw : Bytes, loc : @lib.Locale) -> String {
  let n = raw.length()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < n {
    let b = raw[i]
    if b == 92 && i + 1 < n {
      let e = raw[i + 1].to_int()
      if e >= 48 && e <= 57 {
        let mut value = 0
        let mut digits = 0
        while digits < 3 && i + 1 + digits < n {
          let d = raw[i + 1 + digits].to_int()
          if d < 48 || d > 57 {
            break
          }
          value = value * 8 + (d - 48)
          digits = digits + 1
        }
        bs.push((value & 255).to_byte())
        i = i + 1 + digits
      } else {
        let decoded = match e {
          110 => 10
          116 => 9
          114 => 13
          97 => 7
          98 => 8
          102 => 12
          118 => 11
          92 => 92
          34 => 34
          47 => 47
          _ => e
        }
        bs.push(decoded.to_byte())
        i = i + 2
      }
    } else {
      bs.push(b)
      i = i + 1
    }
  }
  loc.decode(Bytes::from_array(bs))
}

///|
fn is_ident(name : String) -> Bool {
  let cs = name.to_array()
  if cs.length() == 0 {
    return false
  }
  let first = cs[0]
  let ok_first = (first >= 'a' && first <= 'z') ||
    (first >= 'A' && first <= 'Z') ||
    first == '_'
  if !ok_first {
    return false
  }
  let mut i = 1
  while i < cs.length() {
    let c = cs[i]
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    if !ok {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn split_var_assignment(
  raw : Bytes,
  display : String,
  loc : @lib.Locale,
) -> (String, String) {
  let n = raw.length()
  let mut i = 0
  while i < n {
    if raw[i] == 61 {
      let name_bytes = slice_bytes(raw, 0, i)
      let name = @lib.bytes_to_string(name_bytes)
      if !is_ident(name) {
        usage_error("invalid -v option argument: \{display}")
      }
      if has_newline_after_eq(raw) {
        usage_error("newline in string")
      }
      let value = unescape(slice_bytes(raw, i + 1, n), loc)
      return (name, value)
    }
    i = i + 1
  }
  usage_error("invalid -v option argument: \{display}")
  ("", "")
}

///|
/// Literal newline byte in the value part of a raw `name=value` argument
/// (two-character `\n` escape sequences remain allowed).
fn has_newline_after_eq(raw : Bytes) -> Bool {
  let n = raw.length()
  let mut i = 0
  while i < n {
    if raw[i] == 61 {
      let mut j = i + 1
      while j < n {
        if raw[j] == 10 {
          return true
        }
        j = j + 1
      }
      return false
    }
    i = i + 1
  }
  false
}

///|
/// True when a raw operand has the shape `name=value` with an ASCII
/// identifier name, i.e. it is a command-line assignment rather than a
/// file name.
fn looks_like_assignment(raw : Bytes) -> Bool {
  let n = raw.length()
  if n == 0 {
    return false
  }
  let first = raw[0].to_int()
  let ok_first = (first >= 65 && first <= 90) ||
    (first >= 97 && first <= 122) ||
    first == 95
  if !ok_first {
    return false
  }
  let mut i = 1
  while i < n {
    let c = raw[i].to_int()
    if c == 61 {
      return true
    }
    let ok = (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95
    if !ok {
      return false
    }
    i = i + 1
  }
  false
}

///|
fn read_program_file(path : String, loc : @lib.Locale) -> String {
  if path == "-" {
    return read_program_stdin(loc)
  }
  let bytes = @fs.read_file_to_bytes(path) catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't open program file '\{path}': \{msg}")
      @env.exit(2)
    }
  }
  loc.decode(bytes)
}

///|
fn write_stdout(text : String, loc : @lib.Locale) -> Unit {
  if !@lib.write_stdout_text(text, locale=loc) {
    eprintln("moonawk: write error on stdout")
    @env.exit(2)
  }
}

///|
/// Source text of 1-based line `n`, for the " context is" block.
fn source_line(text : String, n : Int32) -> String? {
  let mut line = 1
  let mut start = 0
  let cs = text.to_array()
  let len = cs.length()
  let mut i = 0
  while i <= len {
    if i == len || cs[i] == '\n' {
      if line == n {
        let mut end = i
        if end > start && cs[end - 1] == '\r' {
          end = end - 1
        }
        return Some(String::from_array(cs[start:end]))
      }
      line = line + 1
      start = i + 1
    }
    i = i + 1
  }
  None
}

///|
/// Splits "line N: detail" into its parts; detail falls back to the whole
/// message when the prefix is missing.
fn split_parse_message(msg : String) -> (Int32?, String) {
  let cs = msg.to_array()
  let prefix = "line ".to_array()
  if cs.length() <= prefix.length() {
    return (None, msg)
  }
  let mut k = 0
  while k < prefix.length() {
    if cs[k] != prefix[k] {
      return (None, msg)
    }
    k = k + 1
  }
  let mut j = k
  let mut value = 0
  let mut digits = 0
  while j < cs.length() && cs[j] >= '0' && cs[j] <= '9' {
    value = value * 10 + (cs[j].to_int() - '0'.to_int())
    digits = digits + 1
    j = j + 1
  }
  if digits == 0 || j + 1 >= cs.length() || cs[j] != ':' || cs[j + 1] != ' ' {
    return (None, msg)
  }
  (Some(value), String::from_array(cs[j + 2:]))
}

///|
fn report_parse_error(
  msg : String,
  prog_text : String,
  file_starts : Array[(String, Int32)],
) -> Unit {
  let (line, detail) = split_parse_message(msg)
  let mut mapped_name : String? = None
  match line {
    Some(n) =>
      if file_starts.length() > 1 {
        let mut k = 0
        while k < file_starts.length() {
          let (name, start) = file_starts[k]
          let end = if k + 1 < file_starts.length() {
            file_starts[k + 1].1
          } else {
            2147483647
          }
          if n >= start && n < end {
            mapped_name = Some(name)
            break
          }
          k = k + 1
        }
      }
    None => ()
  }
  match line {
    Some(n) =>
      match mapped_name {
        Some(name) =>
          eprintln(
            "moonawk: syntax error at source line \{n} in file \{name}: \{detail}",
          )
        None => eprintln("moonawk: syntax error at source line \{n}: \{detail}")
      }
    None => eprintln("moonawk: syntax error: \{detail}")
  }
  match line {
    Some(n) =>
      match source_line(prog_text, n) {
        Some(text) => {
          eprintln(" context is")
          eprintln("	\{text}")
        }
        None => ()
      }
    None => ()
  }
}

///|
fn run_awk(
  prog_text : String,
  file_starts : Array[(String, Int32)],
  operands : Array[String],
  fs : String?,
  assigns : Array[(String, String)],
  argv0 : String,
  loc : @lib.Locale,
) -> Unit {
  let prog = @lib.parse_program_locale(prog_text, loc) catch {
    @lib.ParseError(msg) => {
      report_parse_error(msg, prog_text, file_starts)
      @env.exit(2)
    }
  }
  let interp = @lib.Interp::new(
    prog,
    operands,
    argv0~,
    locale=loc,
    stream_stdout=cli_stream_stdout(),
  )
  if fs is Some(f) {
    let sep = if f == "t" { "\t" } else { f }
    interp.assign_global("FS", sep) catch {
      @lib.AwkError(msg) => usage_error(msg)
      _ => usage_error("invalid -F value")
    }
  }
  let mut i = 0
  while i < assigns.length() {
    let (name, value) = assigns[i]
    interp.assign_global(name, value) catch {
      @lib.AwkError(msg) => usage_error(msg)
      _ => usage_error("invalid -v assignment")
    }
    i = i + 1
  }
  interp.run() catch {
    @lib.AwkError(msg) => {
      let pending = interp.output()
      if pending.length() > 0 {
        write_stdout(pending, loc)
      }
      eprintln("moonawk: \{msg}")
      @env.exit(2)
    }
    _ => {
      let pending = interp.output()
      if pending.length() > 0 {
        write_stdout(pending, loc)
      }
      eprintln("moonawk: runtime error")
      @env.exit(2)
    }
  }
  write_stdout(interp.output(), loc)
  let code = interp.exit_code()
  if code != 0 {
    @env.exit(code)
  }
}

///|
fn main {
  let loc = @lib.Locale::from_env()
  let argv = cli_args()
  let raw_argv = cli_arg_bytes()
  let mut i = 1
  let mut fs_opt : String? = None
  let assigns : Array[(String, String)] = []
  let prog_files : Array[String] = []
  let mut prog_text : String? = None
  let operands : Array[String] = []
  let mut options_done = false
  while i < argv.length() {
    let a = argv[i]
    if !options_done && a.length() > 1 && a.code_unit_at(0) == '-' && a != "-" {
      if a == "--" {
        options_done = true
        i = i + 1
      } else if a == "-h" || a == "--help" {
        print_usage()
        return
      } else if a == "-V" || a == "--version" {
        println("moonawk \{@lib.version()}")
        return
      } else if a == "-F" || a == "-v" || a == "-f" {
        if i + 1 >= argv.length() {
          usage_error("option '\{a}' requires an argument")
        }
        if a == "-F" {
          fs_opt = Some(unescape(raw_argv[i + 1], loc))
        } else if a == "-v" {
          assigns.push(split_var_assignment(raw_argv[i + 1], argv[i + 1], loc))
        } else {
          prog_files.push(argv[i + 1])
        }
        i = i + 2
      } else if a.has_prefix("-F") {
        fs_opt = Some(
          unescape(slice_bytes(raw_argv[i], 2, raw_argv[i].length()), loc),
        )
        i = i + 1
      } else if a.has_prefix("-v") {
        assigns.push(
          split_var_assignment(
            slice_bytes(raw_argv[i], 2, raw_argv[i].length()),
            a[2:].to_owned(),
            loc,
          ),
        )
        i = i + 1
      } else if a.has_prefix("-f") {
        prog_files.push(a[2:].to_owned())
        i = i + 1
      } else {
        usage_error("unknown option '\{a}'")
      }
    } else if prog_text is None && prog_files.length() == 0 {
      prog_text = Some(loc.decode(raw_argv[i]))
      options_done = true
      i = i + 1
    } else {
      options_done = true
      if looks_like_assignment(raw_argv[i]) {
        if has_newline_after_eq(raw_argv[i]) {
          usage_error("newline in string")
        }
        operands.push(loc.decode(raw_argv[i]))
      } else {
        operands.push(a)
      }
      i = i + 1
    }
  }
  let mut run_program_files : Array[(String, Int32)] = []
  let program = if prog_files.length() > 0 {
    let sb = StringBuilder()
    let starts : Array[(String, Int32)] = []
    let mut line = 1
    let mut k = 0
    while k < prog_files.length() {
      let content = read_program_file(prog_files[k], loc)
      starts.push((prog_files[k], line))
      sb.write_string(content)
      if content.length() == 0 ||
        content.code_unit_at(content.length() - 1) != '\n' {
        sb.write_char('\n')
        line = line + 1
      }
      let cs = content.to_array()
      let mut j = 0
      while j < cs.length() {
        if cs[j] == '\n' {
          line = line + 1
        }
        j = j + 1
      }
      k = k + 1
    }
    run_program_files = starts
    sb.to_string()
  } else if prog_text is Some(t) {
    t
  } else {
    print_usage()
    @env.exit(2)
    ""
  }
  run_awk(program, run_program_files, operands, fs_opt, assigns, argv[0], loc)
}
