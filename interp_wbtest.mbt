///|
fn run_awk(prog : String, input : String) -> String {
  interpret_with_locale(prog, input, Locale::c_utf8()) catch {
    AwkError(msg) => "ERR: \{msg}"
    _ => "ERR: signal"
  }
}

///|
test "begin print" {
  inspect(run_awk("BEGIN { print \"hello\" }", ""), content="hello\n")
}

///|
test "arithmetic" {
  inspect(run_awk("BEGIN { x = 1 + 2 * 3; print x }", ""), content="7\n")
  inspect(run_awk("BEGIN { print 7 / 2, 2 ^ 10 }", ""), content="3.5 1024\n")
  inspect(
    run_awk("BEGIN { print (1 < 2), (2 <= 2), (3 > 4) }", ""),
    content="1 1 0\n",
  )
}

///|
test "print separator" {
  inspect(run_awk("BEGIN { OFS=\"-\"; print 1, 2, 3 }", ""), content="1-2-3\n")
  inspect(run_awk("BEGIN { ORS=\"|\"; print \"a\" }", ""), content="a|")
}

///|
test "fields" {
  inspect(run_awk("{ print $2 }", "a b c\n"), content="b\n")
  inspect(run_awk("{ print NF }", "a b c\n"), content="3\n")
  inspect(run_awk("{ print $0 }", "hello world\n"), content="hello world\n")
  inspect(
    run_awk("{ $2 = \"X\"; print; print NF }", "a b c\n"),
    content="a X c\n3\n",
  )
  inspect(
    run_awk("BEGIN { OFS=\"-\" } { $4 = \"d\"; print }", "a b c\n"),
    content="a-b-c-d\n",
  )
}

///|
test "field beyond nf" {
  inspect(run_awk("{ print \"[\" $5 \"]\" }", "a b\n"), content="[]\n")
}

///|
test "fs" {
  inspect(run_awk("BEGIN { FS=\":\" } { print $2 }", "a:b:c\n"), content="b\n")
  inspect(run_awk("BEGIN { FS=\"\" } { print $2 }", "abc\n"), content="b\n")
  inspect(run_awk("{ print $1 }", "  a  b\n"), content="a\n")
}

///|
test "nf assignment" {
  inspect(
    run_awk("BEGIN { OFS=\",\" } { NF=2; print }", "a b c d\n"),
    content="a,b\n",
  )
}

///|
test "regex rule" {
  inspect(
    run_awk("$0 ~ /b+/ { print NR }", "abc\nxyz\nbbb\n"),
    content="1\n3\n",
  )
  inspect(run_awk("/xy/ { print \"hit\" }", "abc\nxyz\n"), content="hit\n")
  inspect(run_awk("$1 !~ /^a/ { print $1 }", "abc\nbcd\n"), content="bcd\n")
}

///|
test "sub and gsub" {
  inspect(
    run_awk("{ gsub(/a/, \"X\"); print }", "banana\n"),
    content="bXnXnX\n",
  )
  inspect(run_awk("{ sub(/b/, \"B\"); print }", "bob\n"), content="Bob\n")
  inspect(
    run_awk("BEGIN { s=\"abc\"; n=gsub(/x/, \"y\", s); print n, s }", ""),
    content="0 abc\n",
  )
  inspect(
    run_awk("BEGIN { s=\"az\"; gsub(/a*/, \"x\", s); print s }", ""),
    content="xzx\n",
  )
  inspect(
    run_awk("BEGIN { s=\"a\"; gsub(/a?b?c?/, \"x\", s); print s }", ""),
    content="x\n",
  )
  inspect(
    run_awk("BEGIN { s=\"0a\"; gsub(/[0-9]*/, \"xyz\", s); print s }", ""),
    content="xyzaxyz\n",
  )
}

///|
test "split" {
  inspect(
    run_awk("BEGIN { n = split(\"a:b:c\", arr, \":\"); print n, arr[2] }", ""),
    content="3 b\n",
  )
  inspect(
    run_awk("BEGIN { n = split(\"  a  b \", arr); print n }", ""),
    content="2\n",
  )
  inspect(
    run_awk(
      "BEGIN { n = split(\"a.b\", a, /./); m = split(\"axxb\", b, /x*/); print n, a[2], m, b[1], b[2] }",
      "",
    ),
    content="4  2 a b\n",
  )
  inspect(
    run_awk(
      "BEGIN { n = split(\"a b  c\", a, \" \"); m = split(\"a b  c\", b, / /); print n, m, (\"[\" b[3] \"]\") }",
      "",
    ),
    content="3 4 []\n",
  )
  inspect(
    run_awk(
      "BEGIN { a[\"old\"] = 9; n = split(\"012 x\", a, \" \"); print (\"old\" in a), n, (a[1] == 12), (a[2] == \"x\") }",
      "",
    ),
    content="0 2 1 1\n",
  )
}

///|
test "match and rstart" {
  inspect(
    run_awk("BEGIN { match(\"foobar\", /o+/); print RSTART, RLENGTH }", ""),
    content="2 2\n",
  )
  inspect(
    run_awk("BEGIN { match(\"abc\", /z/); print RSTART, RLENGTH }", ""),
    content="0 -1\n",
  )
  inspect(
    run_awk(
      "BEGIN { print (\"[\" ~ /[[:foo:]]/), (\"[]\" ~ /[[:foo:]]/), (\"o]\" ~ /[[:foo:]]/) }",
      "",
    ),
    content="0 1 1\n",
  )
}

///|
test "functions" {
  inspect(
    run_awk("function f(x) { return x * 2 } BEGIN { print f(21) }", ""),
    content="42\n",
  )
  inspect(
    run_awk("function add(a, b) { return a + b } BEGIN { print add(2, 3) }", ""),
    content="5\n",
  )
}

///|
test "function array by reference" {
  inspect(
    run_awk(
      "function fill(a) { a[\"k\"] = 9 } BEGIN { fill(arr); print arr[\"k\"] }",
      "",
    ),
    content="9\n",
  )
}

///|
test "arrays" {
  inspect(
    run_awk("BEGIN { a[\"x\"]=1; a[\"y\"]=2; print length(a) }", ""),
    content="2\n",
  )
  inspect(
    run_awk(
      "BEGIN { a[1]=1; a[2]=2; s=0; for (k in a) s += a[k]; print s }", "",
    ),
    content="3\n",
  )
  inspect(
    run_awk("BEGIN { a[1]=1; delete a[1]; print length(a) }", ""),
    content="0\n",
  )
  inspect(
    run_awk("BEGIN { a[1]=1; a[2]=2; delete a; print length(a) }", ""),
    content="0\n",
  )
  let autocreate : Array[(String, String)] = [
    ("BEGIN { y = a[\"k\"]; print (\"k\" in a), y+0, (y == \"\") }", "1 0 1\n"),
    ("BEGIN { print a[\"k\"]; print (\"k\" in a) }", "\n1\n"),
    ("BEGIN { b = (\"x\" in a); print (\"x\" in a), b }", "0 0\n"),
    ("BEGIN { delete a[\"no\"]; print (\"no\" in a) }", "0\n"),
    (
      "BEGIN { SUBSEP=\":\"; x = a[1, 2]; print ((1,2) in a), (\"1:2\" in a) }",
      "1 1\n",
    ),
    (
      "function f(v) { return v+0 } BEGIN { r = f(a[\"k\"]); print r, (\"k\" in a) }",
      "0 1\n",
    ),
    (
      "function f(p) { t = p[\"z\"]; return (\"z\" in p) } BEGIN { print f(arr), (\"z\" in arr) }",
      "1 1\n",
    ),
    ("BEGIN { a[\"k\"] += 3; print (\"k\" in a), a[\"k\"] }", "1 3\n"),
    ("BEGIN { a[\"k\"]++; print (\"k\" in a), a[\"k\"] }", "1 1\n"),
    (
      "BEGIN { n = sub(/z/, \"Z\", a[\"new\"]); print n, (\"new\" in a) }", "0 1\n",
    ),
    (
      "BEGIN { x = a[\"p\"]; y = a[\"q\"]; print length(a), (\"p\" in a), (\"q\" in a) }",
      "2 1 1\n",
    ),
  ]
  for c in autocreate {
    let (prog, expected) = c
    inspect(run_awk(prog, ""), content=expected)
  }
}

///|
test "printf" {
  inspect(
    run_awk("BEGIN { printf \"%05.1f|%s|%d\\n\", 3.14159, \"ab\", 7 }", ""),
    content="003.1|ab|7\n",
  )
  inspect(
    run_awk("BEGIN { printf \"%c%c\\n\", 65, \"xyz\" }", ""),
    content="Ax\n",
  )
}

///|
test "control flow" {
  inspect(run_awk("{ if (NR == 1) next; print }", "a\nb\n"), content="b\n")
  inspect(
    run_awk("BEGIN { for (i = 0; i < 3; i++) print i }", ""),
    content="0\n1\n2\n",
  )
  inspect(
    run_awk("BEGIN { i = 0; while (i < 2) { print i; i++ } }", ""),
    content="0\n1\n",
  )
  inspect(
    run_awk("BEGIN { i = 0; do { print i; i++ } while (i < 2) }", ""),
    content="0\n1\n",
  )
  inspect(
    run_awk(
      "BEGIN { for (i = 0; i < 5; i++) { if (i == 2) break; print i } }", "",
    ),
    content="0\n1\n",
  )
}

///|
test "ternary and concat" {
  inspect(
    run_awk("BEGIN { print (1 ? \"yes\" : \"no\") }", ""),
    content="yes\n",
  )
  inspect(run_awk("BEGIN { print \"a\" \"b\" 1 + 2 }", ""), content="ab3\n")
}

///|
test "strnum comparison" {
  inspect(
    run_awk("{ if ($1 < $2) print \"lt\"; else print \"ge\" }", "10 9\n"),
    content="ge\n",
  )
  inspect(run_awk("{ if ($1 == 10) print \"eq\" }", "10.0\n"), content="eq\n")
  inspect(
    run_awk(
      "BEGIN { CONVFMT = \"%.2f\"; a = 1.234; print (a == \"1.23\"), (a == \"1.234\"), (a < \"1.24\") }",
      "",
    ),
    content="1 0 1\n",
  )
  inspect(
    run_awk(
      "BEGIN { print (\"abc\" < \"B\"), (\"2\" < 10), (\"2\" < \"10\") }", "",
    ),
    content="0 0 0\n",
  )
  inspect(
    run_awk("{ print ($1 < 10), ($1 == 2), ($1 < \"10\") }", "2\n"),
    content="1 1 0\n",
  )
  @env.set_env_var("MOONAWK_TEST_ENV_NUM", "042")
  defer @env.unset_env_var("MOONAWK_TEST_ENV_NUM")
  @env.set_env_var("MOONAWK_TEST_ENV_ZERO", "0")
  defer @env.unset_env_var("MOONAWK_TEST_ENV_ZERO")
  @env.set_env_var("MOONAWK_TEST_ENV_SP", " 42 ")
  defer @env.unset_env_var("MOONAWK_TEST_ENV_SP")
  @env.set_env_var("MOONAWK_TEST_ENV_STR", "abc")
  defer @env.unset_env_var("MOONAWK_TEST_ENV_STR")
  inspect(
    run_awk(
      "BEGIN { print (ENVIRON[\"MOONAWK_TEST_ENV_NUM\"] == 42), (ENVIRON[\"MOONAWK_TEST_ENV_NUM\"] == \"042\"), (!ENVIRON[\"MOONAWK_TEST_ENV_ZERO\"]), (ENVIRON[\"MOONAWK_TEST_ENV_SP\"] == 42), (\"MOONAWK_TEST_ENV_NUM\" in ENVIRON) }",
      "",
    ),
    content="1 1 1 1 1\n",
  )
  inspect(
    run_awk(
      "BEGIN { print (ENVIRON[\"MOONAWK_TEST_ENV_STR\"] == 0), (!ENVIRON[\"MOONAWK_TEST_ENV_STR\"]), (ENVIRON[\"MOONAWK_TEST_ENV_STR\"] == \"abc\") }",
      "",
    ),
    content="0 0 1\n",
  )
  inspect(
    run_awk(
      "BEGIN { ENVIRON[\"MOONAWK_TEST_ENV_NUM\"] = \"042\"; print (ENVIRON[\"MOONAWK_TEST_ENV_NUM\"] == 42), (ENVIRON[\"MOONAWK_TEST_ENV_NUM\"] == \"042\") }",
      "",
    ),
    content="0 1\n",
  )
  @fs.write_bytes_to_file("042", b"x\n")
  defer (@fs.remove_file("042") catch { _ => () })
  inspect(
    run_awk_ops("{ print (FILENAME == 42), FILENAME }", ["042"], ""),
    content="1 042\n",
  )
  @fs.write_bytes_to_file("moonawk_test_fn_fa", b"x\n")
  defer (@fs.remove_file("moonawk_test_fn_fa") catch { _ => () })
  inspect(
    run_awk_ops(
      "{ FILENAME = \"042\"; print (FILENAME == 42) }",
      ["moonawk_test_fn_fa"],
      "",
    ),
    content="0\n",
  )
}

///|
test "uninitialized" {
  inspect(run_awk("BEGIN { print x + 0 }", ""), content="0\n")
  inspect(run_awk("BEGIN { print length(x) }", ""), content="0\n")
  inspect(run_awk("BEGIN { print (x == 0), (x == \"\") }", ""), content="1 1\n")
}

///|
test "record separator" {
  inspect(
    run_awk("BEGIN { RS=\";\" } { print NR \":\" $0 }", "a;b;c"),
    content="1:a\n2:b\n3:c\n",
  )
  inspect(
    run_awk("BEGIN { RS=\"\" } { print NR \":\" $0 }", "\n\na\nb\n\n\nc\n"),
    content="1:a\nb\n2:c\n",
  )
}

///|
test "end block" {
  inspect(run_awk("{ s += $1 } END { print s }", "1\n2\n3\n"), content="6\n")
}

///|
test "range pattern" {
  inspect(
    run_awk("/start/, /stop/ { print }", "x\nstart\na\nstop\ny\n"),
    content="start\na\nstop\n",
  )
}

///|
test "increment operators" {
  inspect(
    run_awk("BEGIN { x = 5; print x++, x, ++x, x--, --x }", ""),
    content="5 6 7 7 5\n",
  )
  inspect(run_awk("{ x = $1++++$2; print $1, x }", "1 3\n"), content="2 14\n")
  inspect(run_awk("{ i = 1; print ($++$++i) }", "1 2 3\n"), content="3\n")
}

///|
test "regex literal ends match operand" {
  inspect(
    run_awk("{ print ($1 ~ /abc/ !$2) }", "0 0\nabc 0\n"),
    content="01\n11\n",
  )
  inspect(run_awk("{ print ($1 ~ \"abc\" !$2) }", "0 0\n"), content="0\n")
}

///|
test "overflowing numeric strings compare as strings" {
  inspect(run_awk("{ print ($1 == $2) }", "2e1000 2.0e1000\n"), content="0\n")
  inspect(run_awk("{ print ($1 == $2) }", "2e100 2.000e100\n"), content="1\n")
  inspect(
    run_awk(
      "BEGIN { print (2e1000 + 0), (0e999 + 0), (1e-99999999999 + 0) }", "",
    ),
    content="0 0 0\n",
  )
  inspect(
    run_awk("{ print ($1 + 0), ($1 == \"2e1000\"), ($1 == 2) }", "2e1000\n"),
    content="0 1 0\n",
  )
}

///|
test "compound assignment" {
  inspect(
    run_awk(
      "BEGIN { x = 10; x += 5; x -= 3; x *= 2; x /= 4; x %= 3; print x }", "",
    ),
    content="0\n",
  )
}

///|
test "exit code" {
  inspect(run_awk("BEGIN { exit 3 }", ""), content="")
  let cases : Array[(String, String, Int32, String)] = [
    (
      "BEGIN { exit 5 } END { print \"E1\"; exit } END { print \"E2\" }", "", 5,
      "E1\n",
    ),
    ("{ exit 5 } END { exit }", "a\nb\n", 5, ""),
    (
      "function f() { exit } BEGIN { exit 6 } END { f(); print \"no\" }", "", 6,
      "",
    ),
    ("BEGIN { exit 5 } END { exit 0 }", "", 0, ""),
    ("BEGIN { exit } END { print \"E\" }", "", 0, "E\n"),
    (
      "function f() { exit } { f(); print \"no\" } END { print \"END\" }", "a\nb\n",
      0, "END\n",
    ),
  ]
  for c in cases {
    let (prog, input, code, out) = c
    let p = parse_program(prog) catch { ParseError(_) => abort("parse failed") }
    let it = Interp::new(p, [], locale=Locale::c_utf8())
    it.set_stdin(input)
    it.run() catch {
      _ => abort("unexpected run error")
    }
    assert_eq(it.exit_code(), code)
    assert_eq(it.output(), out)
  }
}

///|
test "sprintf and misc" {
  inspect(
    run_awk("BEGIN { s = sprintf(\"%03d\", 7); print s }", ""),
    content="007\n",
  )
  inspect(
    run_awk("BEGIN { print substr(\"hello\", 2, 3) }", ""),
    content="ell\n",
  )
  inspect(
    run_awk("BEGIN { print index(\"hello\", \"ll\") }", ""),
    content="3\n",
  )
  inspect(
    run_awk("BEGIN { print toupper(\"aBc\") \" \" tolower(\"aBc\") }", ""),
    content="ABC abc\n",
  )
  inspect(
    run_awk(
      "BEGIN { print index(\"\", \"\"), index(\"abc\", \"\"), index(\"abc\", \"c\"), index(\"abc\", \"d\") }",
      "",
    ),
    content="0 1 3 0\n",
  )
  inspect(
    run_awk("{ print length(), length, toupper(), tolower() }", "Ab\n"),
    content="2 2 AB ab\n",
  )
  inspect(
    run_awk(
      "BEGIN { print fflush(), fflush(\"\"), fflush(\"moonawk_never_opened_file_xyz\") }",
      "",
    ),
    content="0 0 -1\n",
  )
}

///|
test "math builtins" {
  inspect(run_awk("BEGIN { print int(3.9), int(-3.9) }", ""), content="3 -3\n")
  inspect(run_awk("BEGIN { print sqrt(16) }", ""), content="4\n")
  inspect(run_awk("BEGIN { print exp(0), log(1) }", ""), content="1 0\n")
  inspect(
    run_awk(
      "BEGIN { print sqrt(-1), log(-1), log(0), exp(1000), exp(-1000), (-2)^0.5, 0^(-1), 10^400; print \"after\", 2^(-3), 10^3, atan2(1) }",
      "",
    ),
    content="1 1 1 1 1 1 1 1\nafter 0.125 1000 1\n",
  )
  inspect(
    run_awk(
      "BEGIN { n = (1e308 * 10) - (1e308 * 10); print (n == n), (n != n), (n != 1), (n == 1), (n < 1), (n >= 1) }",
      "",
    ),
    content="0 1 0 0 0 0\n",
  )
}

///|
test "errors" {
  inspect(
    run_awk("BEGIN { x[1] = 1; print x + 1 }", "")[:3].to_owned(),
    content="ERR",
  )
}

///|
test "assignment to string var then array" {
  inspect(
    run_awk("BEGIN { x = 5; x[1] = 1 }", "")[:3].to_owned(),
    content="ERR",
  )
}

///|
fn run_awk_ops(
  prog : String,
  operands : Array[String],
  input : String,
) -> String {
  let p = parse_program(prog) catch {
    ParseError(msg) => return "PARSE: \{msg}"
  }
  let it = Interp::new(p, operands, locale=Locale::c_utf8())
  it.set_stdin(input)
  it.run() catch {
    AwkError(msg) => return "ERR: \{msg}"
    _ => return "ERR: signal"
  }
  it.output()
}

///|
test "command-line assignment escapes" {
  inspect(
    run_awk_ops("BEGIN { getline; print x }", ["x=\\101\\102"], "go\n"),
    content="AB\n",
  )
  inspect(
    run_awk_ops("BEGIN { getline; print x }", ["x=a\\tb"], "go\n"),
    content="a\tb\n",
  )
  inspect(
    run_awk_ops("BEGIN { getline; print x }", ["x=\\x41\\x42"], "go\n"),
    content="x41x42\n",
  )
  inspect(
    run_awk_ops("BEGIN { getline; print x }", ["x=a\\zb"], "go\n"),
    content="azb\n",
  )
  inspect(
    run_awk_ops("BEGIN { getline; print x }", ["x=\\129"], "go\n"),
    content="Y\n",
  )
  inspect(
    run_awk_ops("BEGIN { getline; print x, length(x) }", ["x=end\\"], "go\n"),
    content="end\\ 4\n",
  )
  inspect(
    run_awk_ops(
      "BEGIN { getline; print x, length(x) }",
      ["x=\\303\\251"],
      "go\n",
    ),
    content="é 1\n",
  )
}

///|
test "hex string escapes" {
  inspect(
    run_awk("BEGIN { print \"H\\x49\\x4a\\x4BL\" }", ""),
    content="HIJKL\n",
  )
  inspect(
    run_awk("BEGIN { print \"\\303\\251\", length(\"\\303\\251\") }", ""),
    content="é 1\n",
  )
  inspect(
    run_awk("BEGIN { print length(\"\\u110000\"), length(\"\\ud800\") }", ""),
    content="3 3\n",
  )
}

///|
test "builtin argument errors" {
  inspect(
    run_awk("BEGIN { length(\"zzzz\", 1) }", ""),
    content="ERR: length: too many arguments",
  )
  inspect(
    run_awk("BEGIN { foo() }", ""),
    content="ERR: calling undefined function foo",
  )
  let bad_exprs = [
    "substr(\"a\")", "substr(\"a\", 1, 2, 3)", "index(\"a\")", "index(\"a\", \"b\", \"c\")",
    "index(\"a\", /b/)", "match(\"a\")", "match(\"a\", \"b\", c)", "split(\"a\")",
    "split(\"a b\", \"x\")", "split(\"a\", x, \",\", 4)", "sub(/a/)", "sub(/a/, \"b\", 1+1)",
    "gsub(/a/, \"b\", \"str\")", "sprintf()", "close()", "close(\"a\", \"b\")",
  ]
  let mut rejected = 0
  for e in bad_exprs {
    let tag = try {
      let _ = parse_program("{ if (0) { y = " + e + " } }")
      "ok"
    } catch {
      ParseError(_) => "parse-error"
    }
    if tag == "parse-error" {
      rejected = rejected + 1
    }
  }
  assert_eq(rejected, 16)
  let good_exprs = [
    "substr(\"a\", 1)", "substr(\"a\", 1, 2)", "index(\"a\", \"b\")", "match(\"a\", /b/)",
    "split(\"a b\", a)", "split(\"a b\", a, / /)", "sub(/a/, \"b\")", "sub(/a/, \"b\", $1)",
    "gsub(/a/, \"b\", arr[1])", "sprintf(\"%d\", 1)", "close(\"x\")",
  ]
  let mut accepted = 0
  for e in good_exprs {
    let tag = try {
      let _ = parse_program("BEGIN { y = " + e + " }")
      "ok"
    } catch {
      ParseError(_) => "error"
    }
    if tag == "ok" {
      accepted = accepted + 1
    }
  }
  assert_eq(accepted, 11)
}

///|
test "field index out of range" {
  inspect(
    run_awk("{ print $40000000000000 }", "x\n"),
    content="ERR: out of range field",
  )
}

///|
test "tuple membership test" {
  inspect(
    run_awk(
      "BEGIN { x[1,2]=3; print ((1,2) in x), ((1,3) in x); print x[1,2] }", "",
    ),
    content="1 0\n3\n",
  )
}

///|
test "newlines inside for header" {
  inspect(
    run_awk("BEGIN { for (i = 0;\n i < 3;\n i++)\n print i }", ""),
    content="0\n1\n2\n",
  )
}

///|
test "missing fields compare as empty strings" {
  inspect(
    run_awk(
      "{ print ($5 == 0), ($5 == \"\"), ($5 == \"0\"), ($5 < 1), ($5 + 0) }", "a:b\n",
    ),
    content="0 1 0 1 0\n",
  )
}

///|
test "division and modulo by zero" {
  inspect(run_awk("BEGIN { print 1 / 0 }", ""), content="ERR: division by zero")
  inspect(
    run_awk("BEGIN { print 1 % 0 }", ""),
    content="ERR: division by zero in mod",
  )
  inspect(
    run_awk("BEGIN { x = 1; x /= 0 }", ""),
    content="ERR: division by zero in /=",
  )
  inspect(
    run_awk("BEGIN { x = 1; x %= 0 }", ""),
    content="ERR: division by zero in %=",
  )
}

///|
test "srand without argument reseeds from the clock" {
  inspect(
    run_awk("BEGIN { a = srand(); b = srand(); print a, (b > 1000000000) }", ""),
    content="1 1\n",
  )
  inspect(
    run_awk("BEGIN { srand(42); x = srand(); print x }", ""),
    content="42\n",
  )
}

///|
test "paragraph mode newline is a field separator" {
  inspect(
    run_awk(
      "BEGIN { RS = \"\"; FS = \",\" } { print NF, $1, $2, $3, $4 }", "a,b\nc,d\n",
    ),
    content="4 a b c d\n",
  )
  inspect(
    run_awk(
      "BEGIN { RS = \"\"; FS = \"[,;]\" } { print NF, $1, $2, $3, $4 }", "a,b\nc;d\n",
    ),
    content="4 a b c d\n",
  )
  inspect(
    run_awk(
      "BEGIN { s = \"a,b\" sprintf(\"%c\", 10) \"c,d\"; print split(s, arr, \",\") }",
      "",
    ),
    content="3\n",
  )
  inspect(run_awk("BEGIN { FS = \",\" } { print NF }", "a,b\n"), content="2\n")
}

///|
test "substr clamps start without shifting length" {
  inspect(
    run_awk("BEGIN { print substr(\"hello\", 0, 3) }", ""),
    content="hel\n",
  )
  inspect(
    run_awk("BEGIN { print substr(\"hello\", -1, 3) }", ""),
    content="hel\n",
  )
  inspect(
    run_awk("BEGIN { print substr(\"hello\", 2, 10) }", ""),
    content="ello\n",
  )
  inspect(
    run_awk("BEGIN { print substr(\"hello\", 0, 10) }", ""),
    content="hello\n",
  )
  inspect(run_awk("BEGIN { print substr(\"hello\", 2, 0) }", ""), content="\n")
  inspect(run_awk("BEGIN { print substr(\"hello\", 9, 3) }", ""), content="\n")
  inspect(run_awk("BEGIN { print substr(\"hello\", 2) }", ""), content="ello\n")
}

///|
test "redirect buffering and sync points" {
  let name = "moonawk_redirect_buffer.tmp"
  if @fs.path_exists(name) {
    @fs.remove_file(name) catch {
      _ => ()
    }
  }
  defer (@fs.remove_file(name) catch { _ => () })
  inspect(
    run_awk(
      "BEGIN { f = \"moonawk_redirect_buffer.tmp\"; print \"a\" > f; print \"b\" > f; r = (getline line < f); print r, line; close(f) }",
      "",
    ),
    content="1 a\n",
  )
  inspect(@fs.read_file_to_string(name), content="a\nb\n")
  @fs.write_bytes_to_file(name, b"old\n")
  inspect(
    run_awk(
      "BEGIN { f = \"moonawk_redirect_buffer.tmp\"; print \"x\" >> f; fflush(f); print \"y\" >> f; close(f); print \"z\" >> f }",
      "",
    ),
    content="",
  )
  inspect(@fs.read_file_to_string(name), content="old\nx\ny\nz\n")
  inspect(
    run_awk(
      "BEGIN { f = \"moonawk_redirect_buffer.tmp\"; printf \"\" > f; close(f) }",
      "",
    ),
    content="",
  )
  inspect(@fs.read_file_to_string(name), content="")
  @fs.remove_file(name)
  inspect(
    run_awk(
      "BEGIN { f = \"moonawk_redirect_buffer.tmp\"; printf \"\" > f; close(f) }",
      "",
    ),
    content="",
  )
  assert_true(@fs.path_exists(name))
  inspect(@fs.read_file_to_string(name), content="")
  inspect(
    run_awk(
      "BEGIN { f = \"moonawk_redirect_buffer.tmp\"; for (i = 0; i < 20000; i++) printf \"abcd\" > f; fflush(f); printf \"middle\" >> f; for (i = 0; i < 1000; i++) printf \"efgh\" > f; close(f); print \"tail\" >> f }",
      "",
    ),
    content="",
  )
  let expected = StringBuilder()
  let mut i = 0
  while i < 20000 {
    expected.write_string("abcd")
    i = i + 1
  }
  expected.write_string("middle")
  i = 0
  while i < 1000 {
    expected.write_string("efgh")
    i = i + 1
  }
  expected.write_string("tail\n")
  assert_eq(@fs.read_file_to_string(name), expected.to_string())
  let f1 = "moonawk_getline_unit1.tmp"
  let f2 = "moonawk_getline_unit2.tmp"
  defer (@fs.remove_file(f1) catch { _ => () })
  defer (@fs.remove_file(f2) catch { _ => () })
  @fs.write_bytes_to_file(f1, b"l1\nl2\nl3\n")
  @fs.write_bytes_to_file(f2, b"m1\nm2\n")
  inspect(
    run_awk(
      "BEGIN { print (getline a < \"moonawk_getline_unit1.tmp\"), a; print (getline a < \"moonawk_getline_unit1.tmp\"), a; print (getline < \"moonawk_getline_unit1.tmp\"), $0; print (getline a < \"moonawk_getline_unit1.tmp\"), a; print close(\"moonawk_getline_unit1.tmp\"); print close(\"moonawk_getline_unit1.tmp\"); getline b < \"moonawk_getline_unit1.tmp\"; print b; close(\"moonawk_getline_unit1.tmp\") }",
      "",
    ),
    content="1 l1\n1 l2\n1 l3\n0 l2\n0\n-1\nl1\n",
  )
  inspect(
    run_awk(
      "BEGIN { print (getline < \"moonawk_no_such_file_xyz\"); print (getline x < \"moonawk_no_such_file_xyz\"); print (getline < \".\") }",
      "",
    ),
    content="-1\n-1\n-1\n",
  )
  inspect(
    run_awk_ops(
      "BEGIN { while ((getline) > 0) printf \"%s|%d|%d|%s|%s\\n\", FILENAME, FNR, NR, x, $0; printf \"END|%s\\n\", x }",
      [f1, "x=42", f2],
      "",
    ),
    content="moonawk_getline_unit1.tmp|1|1||l1\nmoonawk_getline_unit1.tmp|2|2||l2\nmoonawk_getline_unit1.tmp|3|3||l3\nmoonawk_getline_unit2.tmp|1|4|42|m1\nmoonawk_getline_unit2.tmp|2|5|42|m2\nEND|42\n",
  )
  inspect(
    run_awk_ops("{ getline x; print NR, FNR, $0, x }", [f1], ""),
    content="2 2 l1 l2\n3 3 l3 l2\n",
  )
  inspect(
    run_awk(
      "BEGIN { FS = \",\"; getline; FS = \":\"; print $1, $2; getline; print $1, $2 }",
      "a,b\nc:d\n",
    ),
    content="a b\nc d\n",
  )
  let rbin = "moonawk_redirect_rawbin.tmp"
  defer (@fs.remove_file(rbin) catch { _ => () })
  @fs.write_bytes_to_file(rbin, b"\xff\xfe\x80")
  run_awk(
    "BEGIN { printf \"x\" >> \"moonawk_redirect_rawbin.tmp\"; fflush(\"moonawk_redirect_rawbin.tmp\"); printf \"\" >> \"moonawk_redirect_rawbin.tmp\"; close(\"moonawk_redirect_rawbin.tmp\") }",
    "",
  )
  |> ignore
  assert_eq(@fs.read_file_to_bytes(rbin), b"\xff\xfe\x80x")
  let f3 = "moonawk_redirect_reopen.tmp"
  defer (@fs.remove_file(f3) catch { _ => () })
  @fs.write_bytes_to_file(f3, b"stale\n")
  run_awk(
    "BEGIN { print \"one\" > \"moonawk_redirect_reopen.tmp\"; fflush(\"moonawk_redirect_reopen.tmp\"); fflush(\"moonawk_redirect_reopen.tmp\"); print \"two\" >> \"moonawk_redirect_reopen.tmp\"; close(\"moonawk_redirect_reopen.tmp\"); print \"three\" > \"moonawk_redirect_reopen.tmp\"; fflush(\"moonawk_redirect_reopen.tmp\"); print \"four\" > \"moonawk_redirect_reopen.tmp\"; fflush(\"moonawk_redirect_reopen.tmp\"); close(\"moonawk_redirect_reopen.tmp\") }",
    "",
  )
  |> ignore
  assert_eq(@fs.read_file_to_string(f3), "three\nfour\n")
  let f4 = "moonawk_redirect_empty_app.tmp"
  defer (@fs.remove_file(f4) catch { _ => () })
  run_awk(
    "BEGIN { printf \"\" >> \"moonawk_redirect_empty_app.tmp\"; fflush(\"moonawk_redirect_empty_app.tmp\"); close(\"moonawk_redirect_empty_app.tmp\") }",
    "",
  )
  |> ignore
  assert_true(@fs.path_exists(f4))
  assert_eq(@fs.read_file_to_bytes(f4), b"")
}
