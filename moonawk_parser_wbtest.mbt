///|
fn pdump(src : String) -> String {
  parse_program(src).sexpr() catch {
    ParseError(msg) => "PARSE-ERROR: \{msg}"
  }
}

///|
test "begin block: assignments and string escapes" {
  inspect(
    pdump("BEGIN { x = 1.5e3; s = \"a\\tb\" }"),
    content="(program (begin (expr (= x (num 1500))) (expr (= s (str a\\tb)))))",
  )
}

///|
test "default action rule" {
  inspect(
    pdump("{ print $1 }"),
    content="(program (rule (always) (block (print ($ (num 1))))))",
  )
}

///|
test "pattern with redirection" {
  inspect(
    pdump("$1 == \"x\" { print $2 > \"out\" }"),
    content="(program (rule (pattern (eq ($ (num 1)) (str x))) (block (print ($ (num 2)) (redirect-file (str out))))))",
  )
}

///|
test "range pattern with and" {
  inspect(
    pdump("NR > 1 && NR < 5, /end/ { n++ }"),
    content="(program (rule (range (and (gt NR (num 1)) (lt NR (num 5))) (re end)) (block (expr (post++ n)))))",
  )
}

///|
test "arithmetic precedence and power" {
  inspect(
    pdump(
      "BEGIN { x = a + b * c; y = -2^2; z = 2^-3; w = a b - c; v = a - b c }",
    ),
    content="(program (begin (expr (= x (add a (mul b c)))) (expr (= y (neg (pow (num 2) (num 2))))) (expr (= z (pow (num 2) (neg (num 3))))) (expr (= w (cat a (sub b c)))) (expr (= v (cat (sub a b) c)))))",
  )
}

///|
test "match binds looser than not" {
  inspect(
    pdump("{ if (!x ~ /y/) print \"m\" }"),
    content="(program (rule (always) (block (if (match (not x) (re y)) (print (str m))))))",
  )
}

///|
test "field access forms" {
  inspect(
    pdump("{ a = $NF; b = $(i + 1); $i++; $++j }"),
    content="(program (rule (always) (block (expr (= a ($ NF))) (expr (= b ($ (add i (num 1))))) (expr (post++ ($ i))) (expr ($ (pre++ j))))))",
  )
}

///|
test "calls require adjacency, builtins allow space" {
  inspect(
    pdump("BEGIN { f(x, y); f (x); length; substr($0, 1, 2) }"),
    content="(program (begin (expr (call f x y)) (expr (cat f x)) (expr (call length)) (expr (call substr ($ (num 0)) (num 1) (num 2)))))",
  )
}

///|
test "getline variants" {
  inspect(
    pdump(
      "BEGIN { getline; getline v; getline a[k]; \"cmd\" | getline w; getline < \"f\"; getline $1 < file }",
    ),
    content="(program (begin (expr (getline)) (expr (getline v)) (expr (getline (idx a k))) (expr (getline-pipe (str cmd) w)) (expr (getline-file (str f))) (expr (getline-file file ($ (num 1))))))",
  )
}

///|
test "for, for-in and do-while" {
  inspect(
    pdump(
      "{ for (k in a) print k; for (i = 0; i < 3; i++) print i; for (;;) break; do n++; while (n < 3) }",
    ),
    content="(program (rule (always) (block (for-in k a (print k)) (for (= i (num 0)) (lt i (num 3)) (post++ i) (print i)) (for - - - break) (do-while (expr (post++ n)) (lt n (num 3))))))",
  )
}

///|
test "function definitions" {
  inspect(
    pdump("function f(a, b) { return a b }"),
    content="(program (func f (a b) (return (cat a b))))",
  )
  inspect(pdump("function g() { }"), content="(program (func g ()))")
}

///|
test "print forms and redirections" {
  inspect(
    pdump("{ print; print a, b; print a > b; print (a > b) }"),
    content="(program (rule (always) (block (print) (print a b) (print a (redirect-file b)) (print (gt a b)))))",
  )
  inspect(
    pdump("{ print a >> \"f\"; print a | \"sort\" }"),
    content="(program (rule (always) (block (print a (redirect-append (str f))) (print a (redirect-pipe (str sort))))))",
  )
}

///|
test "printf with tuple argument list" {
  inspect(
    pdump("BEGIN { printf \"%d\\n\", x; printf(\"%s\", y) | \"cat\" }"),
    content="(program (begin (printf (str %d\\n) x) (printf (str %s) y (redirect-pipe (str cat)))))",
  )
}

///|
test "membership, next, delete, exit" {
  inspect(
    pdump("{ if ((i, j) in seen) next; delete a[i]; delete b; exit 2 }"),
    content="(program (rule (always) (block (if (in (tuple i j) seen) next) (delete a i) (delete b) (exit (num 2)))))",
  )
}

///|
test "pattern-only rule" {
  inspect(pdump("/foo/"), content="(program (rule (pattern (re foo)) -))")
}

///|
test "compound assignment and ternary chain" {
  inspect(
    pdump("{ x += 2; y = a ? b : c ? d : e; i = j = 3 }"),
    content="(program (rule (always) (block (expr (+= x (num 2))) (expr (= y (?: a b (?: c d e)))) (expr (= i (= j (num 3)))))))",
  )
}

///|
test "multiple rules on separate lines" {
  inspect(
    pdump("/a/ { x++ }\n/b/ { x-- }"),
    content="(program (rule (pattern (re a)) (block (expr (post++ x)))) (rule (pattern (re b)) (block (expr (post-- x)))))",
  )
}

///|
test "while with parenthesized getline" {
  inspect(
    pdump("BEGIN { while ((getline line < \"f\") > 0) n++ }"),
    content="(program (begin (while (gt (getline-file (str f) line) (num 0)) (expr (post++ n)))))",
  )
}

///|
test "rejects assignment to non-lvalue" {
  inspect(
    pdump("{ 1 = 2 }"),
    content="PARSE-ERROR: line 1: assignment to non-lvalue",
  )
}

///|
test "rejects unterminated block" {
  inspect(pdump("{ print"), content="PARSE-ERROR: line 1: unterminated block")
}

///|
test "nextfile keyword" {
  inspect(
    pdump("{ nextfile }"),
    content="(program (rule (always) (block nextfile)))",
  )
}
