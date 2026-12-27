///|
test "version matches moon.mod release" {
  assert_eq(@moonawk.version(), "0.1.10")
}

///|
test "README library example" {
  let input = "moonbitlang/x 0.5.10 runtime\n" +
    "moonbitlang/core 0.6.0 runtime\n" +
    "tooling/cli 1.2.0 dev\n"
  let out = @moonawk.interpret("$3 == \"dev\" { print $1 }", input) catch {
    @moonawk.AwkError(msg) => {
      println(msg)
      ""
    }
    _ => ""
  }
  assert_eq(out, "tooling/cli\n")
}

///|
test "public interpret filters fields and aggregates" {
  let input = "10.0.0.7 GET\n10.0.0.9 POST\n10.0.0.7 POST\n"
  let out = @moonawk.interpret(
    "$2 == \"GET\" { hits[$1]++ } END { print hits[\"10.0.0.7\"], length(hits) }",
    input,
  ) catch {
    _ => "error"
  }
  assert_eq(out, "1 1\n")
}

///|
test "interpret_with_locale honors explicit LC_NUMERIC profile" {
  let env : Map[String, String] = Map([("LC_NUMERIC", "de_DE.UTF-8")])
  let loc = @moonawk.Locale::resolve(env)
  let comma = @moonawk.interpret_with_locale(
    "BEGIN { printf \"%.1f\\n\", 2.5 }", "", loc,
  ) catch {
    _ => "error"
  }
  assert_eq(comma, "2,5\n")
  let dot = @moonawk.interpret_with_locale(
    "BEGIN { printf \"%.1f\\n\", 2.5 }",
    "",
    @moonawk.Locale::posix(),
  ) catch {
    _ => "error"
  }
  assert_eq(dot, "2.5\n")
}

///|
test "interpret raises AwkError for syntax and runtime errors" {
  let syntax_err = @moonawk.interpret("BEGIN { x = ( }", "") catch {
    @moonawk.AwkError(msg) => "awk: \{msg}"
    _ => "other"
  }
  assert_true(syntax_err.has_prefix("awk: "))
  let runtime_err = @moonawk.interpret("BEGIN { a[1] = 1; print a }", "") catch {
    @moonawk.AwkError(msg) => "awk: \{msg}"
    _ => "other"
  }
  assert_true(runtime_err.has_prefix("awk: "))
}
