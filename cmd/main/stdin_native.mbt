///|
fn read_program_stdin() -> String {
  let bytes = @fs.open("/dev/stdin", mode=@fs.ReadOnly) catch {
    @fs.IOError(msg) => {
      eprintln("moonawk: can't read program from standard input: \{msg}")
      @env.exit(2)
    }
    _ => {
      eprintln("moonawk: can't read program from standard input")
      @env.exit(2)
    }
  } |> (
    f => {
      let data = f.read_all() catch {
        _ => {
          eprintln("moonawk: can't read program from standard input")
          @env.exit(2)
        }
      }
      f.close()
      data
    }
  )
  @utf8.decode_lossy(bytes[:])
}
