///|
fn read_stdin_raw() -> String raise AwkError {
  let bytes = @fs.read_file_to_bytes("/dev/stdin") catch {
    @fs.IOError(msg) => raise AwkError("can't read standard input: \{msg}")
  }
  bytes_to_string(bytes)
}
