///|
fn read_stdin_raw() -> String raise AwkError {
  let bytes = try {
    let f = @fs.open("/dev/stdin", mode=@fs.ReadOnly)
    let data = f.read_all()
    f.close()
    data
  } catch {
    @fs.IOError(msg) => raise AwkError("can't read standard input: \{msg}")
    _ => raise AwkError("can't read standard input")
  }
  @utf8.decode_lossy(bytes[:])
}
