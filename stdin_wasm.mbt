///|
pub fn read_stdin_bytes() -> Bytes raise AwkError {
  @fs.read_file_to_bytes("/dev/stdin") catch {
    @fs.IOError(msg) => raise AwkError("can't read standard input: \{msg}")
  }
}

///|
pub fn read_command_bytes(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> (Bytes, Int32) raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
fn open_command_reader(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
fn read_command_chunk(_id : Int32, _cmd : String) -> Bytes raise AwkError {
  raise AwkError("command pipes are not supported on this target")
}

///|
fn close_command_reader(_id : Int32) -> Int32 {
  -1
}

///|
pub fn open_command_writer(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
pub fn write_command_writer(
  _id : Int32,
  _text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  let _ = locale
  false
}

///|
pub fn close_command_writer(_id : Int32) -> Int32 {
  -1
}

///|
/// This target cannot spawn processes, so system(3) "fails" like on a host
/// without a shell: AWK sees -1.
pub fn run_system_command(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 {
  let _ = locale
  -1
}

///|
/// Writes to standard error; hosts without /dev/stderr fall back to eprintln.
pub fn write_stderr_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  @fs.write_bytes_to_file("/dev/stderr", locale.encode(text)) catch {
    @fs.IOError(_) => {
      let n = text.length()
      if n > 0 && text.code_unit_at(n - 1) == '\n' {
        eprintln(text[:n - 1].to_owned())
      } else {
        eprintln(text)
      }
    }
  }
  true
}

///|
/// Writes the interpreter's output; hosts without /dev/stdout fall back to
/// the print builtin. Write errors are not observable on this target.
pub fn write_stdout_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  @fs.write_bytes_to_file("/dev/stdout", locale.encode(text)) catch {
    @fs.IOError(_) => {
      let n = text.length()
      if n > 0 && text.code_unit_at(n - 1) == '\n' {
        println(text[:n - 1].to_owned())
      } else {
        println(text)
      }
    }
  }
  true
}
