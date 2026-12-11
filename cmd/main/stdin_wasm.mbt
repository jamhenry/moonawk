///|
fn read_program_stdin() -> String {
  @fs.read_file_to_string("/dev/stdin") catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
  }
}
