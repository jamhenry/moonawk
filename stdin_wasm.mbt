///|
fn read_stdin_raw() -> String raise AwkError {
  @fs.read_file_to_string("/dev/stdin") catch {
    @fs.IOError(msg) => raise AwkError("can't read standard input: \{msg}")
  }
}
