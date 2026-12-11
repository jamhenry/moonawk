///|
fn read_program_stdin() -> String {
  let bytes = @fs.read_file_to_bytes("/dev/stdin") catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
  }
  @lib.bytes_to_string(bytes)
}
