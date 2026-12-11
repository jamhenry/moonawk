///|
fn read_program_stdin() -> String {
  let file = @fs.open("/dev/stdin", mode=@fs.ReadOnly) catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
    _ => {
      eprintln("moonawk: can't read program from standard input")
      @env.exit(2)
    }
  }
  let data = file.read_all() catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
    _ => {
      eprintln("moonawk: can't read program from standard input")
      @env.exit(2)
    }
  }
  file.close()
  @utf8.decode_lossy(data[:])
}
