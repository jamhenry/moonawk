///|
fn read_stdin_raw() -> String raise AwkError {
  let bytes = @fs.read_file_to_bytes("/dev/stdin") catch {
    @fs.IOError(msg) => raise AwkError("can't read standard input: \{msg}")
  }
  bytes_to_string(bytes)
}

///|
pub fn read_command_bytes(_cmd : String) -> (Bytes, Int32) raise AwkError {
  raise AwkError("command pipes are not supported on this target")
}

///|
/// Writes the interpreter's output; hosts without /dev/stdout fall back to
/// the print builtin. Write errors are not observable on this target.
pub fn write_stdout_text(text : String) -> Bool {
  if text.length() == 0 {
    return true
  }
  @fs.write_bytes_to_file("/dev/stdout", string_to_bytes(text)) catch {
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
