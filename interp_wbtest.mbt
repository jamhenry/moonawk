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
}

///|
test "math builtins" {
  inspect(run_awk("BEGIN { print int(3.9), int(-3.9) }", ""), content="3 -3\n")
  inspect(run_awk("BEGIN { print sqrt(16) }", ""), content="4\n")
  inspect(run_awk("BEGIN { print exp(0), log(1) }", ""), content="1 0\n")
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
    content="AB\n",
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
}
