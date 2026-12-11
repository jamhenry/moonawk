///|
/// Embeds MoonAWK as a rule engine: the interpreter runs the script against
/// an in-memory string and returns the accumulated output, no process or
/// temp files involved.
fn main {
  let input = "moonbitlang/x 0.5.10 runtime\n" +
    "moonbitlang/core 0.6.0 runtime\n" +
    "tooling/cli 1.2.0 dev\n"
  let out = @lib.interpret("$3 == \"dev\" { print $1 }", input) catch {
    @lib.AwkError(msg) => {
      println("moonawk error: \{msg}")
      return
    }
    _ => return
  }
  println(out[0:out.length() - 1])
}
