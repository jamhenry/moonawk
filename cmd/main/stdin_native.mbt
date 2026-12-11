///|
fn read_program_stdin() -> String {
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
  @lib.bytes_to_string(data)
}
