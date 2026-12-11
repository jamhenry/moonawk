///|
fn print_usage() -> Unit {
  println("moonawk \{@lib.version()} - POSIX AWK interpreter in MoonBit")
  println("")
  println("Usage:")
  println("  moonawk [options] 'program' [file ...]")
  println("  moonawk [options] -f program.awk [file ...]")
  println("")
  println("Options:")
  println("  -f FILE       read the AWK program from FILE")
  println("  -F FS         set the field separator before execution")
  println("  -v VAR=VALUE  set an AWK variable before execution")
  println("  -h, --help    show this help")
  println("  -V, --version show the version")
}

///|
fn main {
  let argv = @env.args()
  if argv.length() > 1 {
    let first = argv[1]
    if first == "-V" || first == "--version" {
      println("moonawk \{@lib.version()}")
      return
    }
    if first != "-h" && first != "--help" {
      println("moonawk: program execution is not implemented yet (milestone 2)")
      @env.exit(2)
    }
  }
  print_usage()
}
