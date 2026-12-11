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
fn unescape(s : String) -> String {
  let cs = s.to_array()
  let sb = StringBuilder()
  let n = cs.length()
  let mut i = 0
  while i < n {
    let c = cs[i]
    if c == '\\' && i + 1 < n {
      let e = cs[i + 1]
      if e >= '0' && e <= '7' {
        let mut value = 0
        let mut digits = 0
        while digits < 3 && i + 1 + digits < n {
          let d = cs[i + 1 + digits]
          if d < '0' || d > '7' {
            break
          }
          value = value * 8 + (d.to_int() - '0'.to_int())
          digits = digits + 1
        }
        sb.write_char(value.unsafe_to_char())
        i = i + 1 + digits
      } else {
        let decoded = match e {
          'n' => '\n'
          't' => '\t'
          'r' => '\r'
          'a' => '\u{07}'
          'b' => '\u{08}'
          'f' => '\u{0C}'
          'v' => '\u{0B}'
          '\\' => '\\'
          '"' => '"'
          '/' => '/'
          _ => e
        }
        sb.write_char(decoded)
        i = i + 2
      }
    } else {
      sb.write_char(c)
      i = i + 1
    }
  }
  sb.to_string()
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
fn split_var_assignment(text : String) -> (String, String) {
  let cs = text.to_array()
  let mut i = 0
  while i < cs.length() {
    if cs[i] == '=' {
      let name = String::from_array(cs[0:i])
      if !is_ident(name) {
        usage_error("invalid -v option argument: \{text}")
      }
      return (name, String::from_array(cs[i + 1:cs.length()]))
    }
    i = i + 1
  }
  usage_error("invalid -v option argument: \{text}")
  ("", "")
}

///|
fn read_program_file(path : String) -> String {
  if path == "-" {
    return read_program_stdin()
  }
  let bytes = @fs.read_file_to_bytes(path) catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't open program file '\{path}': \{msg}")
      @env.exit(2)
    }
  }
  @lib.bytes_to_string(bytes)
}

///|
fn write_stdout(text : String) -> Unit {
  if text.length() == 0 {
    return
  }
  @fs.write_bytes_to_file("/dev/stdout", @lib.string_to_bytes(text)) catch {
    @fs.IOError(_) => {
      let n = text.length()
      if n > 0 && text.code_unit_at(n - 1) == '\n' {
        println(text[:n - 1].to_owned())
      } else {
        println(text)
      }
    }
  }
}

///|
fn find_line_number(msg : String) -> Int32? {
  let needle = "line ".to_array()
  let cs = msg.to_array()
  let mut i = 0
  let n = cs.length()
  while i + needle.length() <= n {
    let mut k = 0
    let mut hit = true
    while k < needle.length() {
      if cs[i + k] != needle[k] {
        hit = false
        break
      }
      k = k + 1
    }
    if hit {
      let mut j = i + needle.length()
      let mut value = 0
      let mut digits = 0
      while j < n && cs[j] >= '0' && cs[j] <= '9' {
        value = value * 10 + (cs[j].to_int() - '0'.to_int())
        digits = digits + 1
        j = j + 1
      }
      if digits > 0 {
        return Some(value)
      }
    }
    i = i + 1
  }
  None
}

///|
fn run_awk(
  prog_text : String,
  file_starts : Array[(String, Int32)],
  operands : Array[String],
  fs : String?,
  assigns : Array[String],
  argv0 : String,
) -> Unit {
  let prog = @lib.parse_program(prog_text) catch {
    @lib.ParseError(msg) => {
      let mut reported = false
      if file_starts.length() > 1 {
        match find_line_number(msg) {
          Some(line) => {
            let mut k = 0
            while k < file_starts.length() {
              let (name, start) = file_starts[k]
              let end = if k + 1 < file_starts.length() {
                file_starts[k + 1].1
              } else {
                2147483647
              }
              if line >= start && line < end {
                eprintln("moonawk: syntax error in file \{name}: \{msg}")
                reported = true
                break
              }
              k = k + 1
            }
          }
          None => ()
        }
      }
      if !reported {
        eprintln("moonawk: syntax error: \{msg}")
      }
      @env.exit(2)
    }
  }
  let interp = @lib.Interp::new(prog, operands, argv0~)
  if fs is Some(f) {
    let sep = if f == "t" { "\t" } else { f }
    interp.assign_global("FS", unescape(sep)) catch {
      @lib.AwkError(msg) => usage_error(msg)
      _ => usage_error("invalid -F value")
    }
  }
  let mut i = 0
  while i < assigns.length() {
    let (name, value) = split_var_assignment(assigns[i])
    interp.assign_global(name, unescape(value)) catch {
      @lib.AwkError(msg) => usage_error(msg)
      _ => usage_error("invalid -v assignment")
    }
    i = i + 1
  }
  interp.run() catch {
    @lib.AwkError(msg) => {
      eprintln("moonawk: \{msg}")
      @env.exit(2)
    }
    _ => {
      eprintln("moonawk: runtime error")
      @env.exit(2)
    }
  }
  write_stdout(interp.output())
  let code = interp.exit_code()
  if code != 0 {
    @env.exit(code)
  }
}

///|
fn main {
  let argv = @env.args()
  let mut i = 1
  let mut fs_opt : String? = None
  let assigns : Array[String] = []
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
        let arg = argv[i + 1]
        if a == "-F" {
          fs_opt = Some(arg)
        } else if a == "-v" {
          assigns.push(arg)
        } else {
          prog_files.push(arg)
        }
        i = i + 2
      } else if a.has_prefix("-F") {
        fs_opt = Some(a[2:].to_owned())
        i = i + 1
      } else if a.has_prefix("-v") {
        assigns.push(a[2:].to_owned())
        i = i + 1
      } else if a.has_prefix("-f") {
        prog_files.push(a[2:].to_owned())
        i = i + 1
      } else {
        usage_error("unknown option '\{a}'")
      }
    } else if prog_text is None && prog_files.length() == 0 {
      prog_text = Some(a)
      i = i + 1
    } else {
      operands.push(a)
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
      let content = read_program_file(prog_files[k])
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
  run_awk(program, run_program_files, operands, fs_opt, assigns, argv[0])
}
