///|
fn cli_stream_stdout() -> Bool {
  false
}

///|
fn read_program_stdin(loc : @lib.Locale) -> String {
  let data = @lib.read_stdin_bytes() catch {
    @lib.AwkError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
    _ => {
      eprintln("moonawk: can't read program from standard input")
      @env.exit(2)
    }
  }
  loc.decode(data)
}
