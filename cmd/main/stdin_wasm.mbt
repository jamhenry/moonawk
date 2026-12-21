///|
fn cli_stream_stdout() -> Bool {
  false
}

///|
fn read_program_stdin(loc : @lib.Locale) -> String {
  let bytes = @fs.read_file_to_bytes("/dev/stdin") catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
  }
  loc.decode(bytes)
}
