///|
/// Abstract syntax tree for POSIX AWK programs.
///
/// Expressions carry the lvalue distinction structurally: only `EVar`,
/// `EField` and `EIndex` can appear on the left of an assignment.

///|
pub(all) enum UnOp {
  UNeg
  UPos
  UNot
}

///|
pub(all) enum BinOp {
  OpAdd
  OpSub
  OpMul
  OpDiv
  OpMod
  OpPow
  OpConcat
  OpLt
  OpLe
  OpGt
  OpGe
  OpEq
  OpNe
  OpMatch
  OpNotMatch
}

///|
pub(all) enum AssocOp {
  ASet
  AAdd
  ASub
  AMul
  ADiv
  AMod
  APow
}

///|
pub(all) enum GetlineSource {
  GMain
  GFile(Expr)
  GPipe(Expr)
}

///|
pub(all) enum Expr {
  ENum(Double)
  EStr(String)
  ERegex(String)
  EVar(String)
  EField(Expr)
  EIndex(String, Array[Expr])
  ECall(String, Array[Expr])
  EUnary(UnOp, Expr)
  EBinary(BinOp, Expr, Expr)
  EAnd(Expr, Expr)
  EOr(Expr, Expr)
  ETernary(Expr, Expr, Expr)
  EAssign(AssocOp, Expr, Expr)
  EPreIncr(Expr)
  EPreDecr(Expr)
  EPostIncr(Expr)
  EPostDecr(Expr)
  EGetline(GetlineSource, Expr?)
  EIn(Expr, String)
  ETuple(Array[Expr])
}

///|
pub(all) enum Redirect {
  RFile(Expr)
  RAppend(Expr)
  RPipe(Expr)
}

///|
pub(all) enum Stmt {
  SExpr(Expr)
  SPrint(Array[Expr], Redirect?)
  SPrintf(Array[Expr], Redirect?)
  SIf(Expr, Stmt, Stmt?)
  SWhile(Expr, Stmt)
  SDoWhile(Stmt, Expr)
  SFor(Expr?, Expr?, Expr?, Stmt)
  SForIn(String, String, Stmt)
  SBlock(Array[Stmt])
  SNext
  SNextFile
  SExit(Expr?)
  SReturn(Expr?)
  SBreak
  SContinue
  SDelete(String, Array[Expr]?)
  SEmpty
}

///|
pub(all) enum RulePattern {
  PAlways
  PExpr(Expr)
  PRange(Expr, Expr)
}

///|
pub(all) struct Rule {
  pattern : RulePattern
  /// `None` means the default action `{ print }`.
  action : Array[Stmt]?
}

///|
pub(all) struct FuncDef {
  name : String
  params : Array[String]
  body : Array[Stmt]
}

///|
pub(all) struct Program {
  begin : Array[Array[Stmt]]
  end_blocks : Array[Array[Stmt]]
  rules : Array[Rule]
  funcs : Map[String, FuncDef]
}

///|
fn escape_into(s : String, buf : StringBuilder) -> Unit {
  for c in s {
    match c {
      '\\' => buf.write_string("\\\\")
      '\n' => buf.write_string("\\n")
      '\t' => buf.write_string("\\t")
      '\r' => buf.write_string("\\r")
      '"' => buf.write_string("\\\"")
      _ => buf.write_char(c)
    }
  }
}

///|
fn num_text(n : Double) -> String {
  "\{n}"
}

///|
fn unop_name(op : UnOp) -> String {
  match op {
    UNeg => "neg"
    UPos => "pos"
    UNot => "not"
  }
}

///|
fn binop_name(op : BinOp) -> String {
  match op {
    OpAdd => "add"
    OpSub => "sub"
    OpMul => "mul"
    OpDiv => "div"
    OpMod => "mod"
    OpPow => "pow"
    OpConcat => "cat"
    OpLt => "lt"
    OpLe => "le"
    OpGt => "gt"
    OpGe => "ge"
    OpEq => "eq"
    OpNe => "ne"
    OpMatch => "match"
    OpNotMatch => "nmatch"
  }
}

///|
fn assoc_name(op : AssocOp) -> String {
  match op {
    ASet => "="
    AAdd => "+="
    ASub => "-="
    AMul => "*="
    ADiv => "/="
    AMod => "%="
    APow => "^="
  }
}

///|
fn write_getline(
  file : StringBuilder,
  src : GetlineSource,
  target : Expr?,
) -> Unit {
  match (src, target) {
    (GMain, None) => file.write_string("(getline)")
    (GMain, Some(t)) => {
      file.write_string("(getline ")
      write_expr(t, file)
      file.write_string(")")
    }
    (GFile(f), None) => {
      file.write_string("(getline-file ")
      write_expr(f, file)
      file.write_string(")")
    }
    (GFile(f), Some(t)) => {
      file.write_string("(getline-file ")
      write_expr(f, file)
      file.write_string(" ")
      write_expr(t, file)
      file.write_string(")")
    }
    (GPipe(c), None) => {
      file.write_string("(getline-pipe ")
      write_expr(c, file)
      file.write_string(")")
    }
    (GPipe(c), Some(t)) => {
      file.write_string("(getline-pipe ")
      write_expr(c, file)
      file.write_string(" ")
      write_expr(t, file)
      file.write_string(")")
    }
  }
}

///|
pub fn write_expr(e : Expr, buf : StringBuilder) -> Unit {
  match e {
    ENum(n) => {
      buf.write_string("(num ")
      buf.write_string(num_text(n))
      buf.write_string(")")
    }
    EStr(s) => {
      buf.write_string("(str ")
      escape_into(s, buf)
      buf.write_string(")")
    }
    ERegex(r) => {
      buf.write_string("(re ")
      buf.write_string(r)
      buf.write_string(")")
    }
    EVar(name) => buf.write_string(name)
    EField(idx) => {
      buf.write_string("($ ")
      write_expr(idx, buf)
      buf.write_string(")")
    }
    EIndex(name, subs) => {
      buf.write_string("(idx ")
      buf.write_string(name)
      for s in subs {
        buf.write_string(" ")
        write_expr(s, buf)
      }
      buf.write_string(")")
    }
    ECall(name, args) => {
      buf.write_string("(call ")
      buf.write_string(name)
      for a in args {
        buf.write_string(" ")
        write_expr(a, buf)
      }
      buf.write_string(")")
    }
    EUnary(op, x) => {
      buf.write_string("(")
      buf.write_string(unop_name(op))
      buf.write_string(" ")
      write_expr(x, buf)
      buf.write_string(")")
    }
    EBinary(op, l, r) => {
      buf.write_string("(")
      buf.write_string(binop_name(op))
      buf.write_string(" ")
      write_expr(l, buf)
      buf.write_string(" ")
      write_expr(r, buf)
      buf.write_string(")")
    }
    EAnd(l, r) => {
      buf.write_string("(and ")
      write_expr(l, buf)
      buf.write_string(" ")
      write_expr(r, buf)
      buf.write_string(")")
    }
    EOr(l, r) => {
      buf.write_string("(or ")
      write_expr(l, buf)
      buf.write_string(" ")
      write_expr(r, buf)
      buf.write_string(")")
    }
    ETernary(c, a, b) => {
      buf.write_string("(?: ")
      write_expr(c, buf)
      buf.write_string(" ")
      write_expr(a, buf)
      buf.write_string(" ")
      write_expr(b, buf)
      buf.write_string(")")
    }
    EAssign(op, l, r) => {
      buf.write_string("(")
      buf.write_string(assoc_name(op))
      buf.write_string(" ")
      write_expr(l, buf)
      buf.write_string(" ")
      write_expr(r, buf)
      buf.write_string(")")
    }
    EPreIncr(x) => {
      buf.write_string("(pre++ ")
      write_expr(x, buf)
      buf.write_string(")")
    }
    EPreDecr(x) => {
      buf.write_string("(pre-- ")
      write_expr(x, buf)
      buf.write_string(")")
    }
    EPostIncr(x) => {
      buf.write_string("(post++ ")
      write_expr(x, buf)
      buf.write_string(")")
    }
    EPostDecr(x) => {
      buf.write_string("(post-- ")
      write_expr(x, buf)
      buf.write_string(")")
    }
    EGetline(src, target) => write_getline(buf, src, target)
    EIn(l, name) => {
      buf.write_string("(in ")
      write_expr(l, buf)
      buf.write_string(" ")
      buf.write_string(name)
      buf.write_string(")")
    }
    ETuple(items) => {
      buf.write_string("(tuple")
      for x in items {
        buf.write_string(" ")
        write_expr(x, buf)
      }
      buf.write_string(")")
    }
  }
}

///|
/// Renders an expression as an s-expression, used by tests and debugging.
pub fn Expr::sexpr(self : Expr) -> String {
  let buf = StringBuilder()
  write_expr(self, buf)
  buf.to_string()
}

///|
fn write_redirect(r : Redirect, buf : StringBuilder) -> Unit {
  match r {
    RFile(e) => {
      buf.write_string(" (redirect-file ")
      write_expr(e, buf)
      buf.write_string(")")
    }
    RAppend(e) => {
      buf.write_string(" (redirect-append ")
      write_expr(e, buf)
      buf.write_string(")")
    }
    RPipe(e) => {
      buf.write_string(" (redirect-pipe ")
      write_expr(e, buf)
      buf.write_string(")")
    }
  }
}

///|
pub fn write_stmt(s : Stmt, buf : StringBuilder) -> Unit {
  match s {
    SExpr(e) => {
      buf.write_string("(expr ")
      write_expr(e, buf)
      buf.write_string(")")
    }
    SPrint(args, redirect) => {
      buf.write_string("(print")
      for a in args {
        buf.write_string(" ")
        write_expr(a, buf)
      }
      if redirect is Some(r) {
        write_redirect(r, buf)
      }
      buf.write_string(")")
    }
    SPrintf(args, redirect) => {
      buf.write_string("(printf")
      for a in args {
        buf.write_string(" ")
        write_expr(a, buf)
      }
      if redirect is Some(r) {
        write_redirect(r, buf)
      }
      buf.write_string(")")
    }
    SIf(c, t, e) => {
      buf.write_string("(if ")
      write_expr(c, buf)
      buf.write_string(" ")
      write_stmt(t, buf)
      if e is Some(es) {
        buf.write_string(" ")
        write_stmt(es, buf)
      }
      buf.write_string(")")
    }
    SWhile(c, body) => {
      buf.write_string("(while ")
      write_expr(c, buf)
      buf.write_string(" ")
      write_stmt(body, buf)
      buf.write_string(")")
    }
    SDoWhile(body, c) => {
      buf.write_string("(do-while ")
      write_stmt(body, buf)
      buf.write_string(" ")
      write_expr(c, buf)
      buf.write_string(")")
    }
    SFor(init, cond, incr, body) => {
      buf.write_string("(for ")
      match init {
        Some(e) => write_expr(e, buf)
        None => buf.write_string("-")
      }
      buf.write_string(" ")
      match cond {
        Some(e) => write_expr(e, buf)
        None => buf.write_string("-")
      }
      buf.write_string(" ")
      match incr {
        Some(e) => write_expr(e, buf)
        None => buf.write_string("-")
      }
      buf.write_string(" ")
      write_stmt(body, buf)
      buf.write_string(")")
    }
    SForIn(key, arr, body) => {
      buf.write_string("(for-in ")
      buf.write_string(key)
      buf.write_string(" ")
      buf.write_string(arr)
      buf.write_string(" ")
      write_stmt(body, buf)
      buf.write_string(")")
    }
    SBlock(stmts) => {
      buf.write_string("(block")
      for st in stmts {
        buf.write_string(" ")
        write_stmt(st, buf)
      }
      buf.write_string(")")
    }
    SNext => buf.write_string("next")
    SNextFile => buf.write_string("nextfile")
    SExit(e) => {
      buf.write_string("(exit")
      if e is Some(x) {
        buf.write_string(" ")
        write_expr(x, buf)
      }
      buf.write_string(")")
    }
    SReturn(e) => {
      buf.write_string("(return")
      if e is Some(x) {
        buf.write_string(" ")
        write_expr(x, buf)
      }
      buf.write_string(")")
    }
    SBreak => buf.write_string("break")
    SContinue => buf.write_string("continue")
    SDelete(name, subs) => {
      buf.write_string("(delete ")
      buf.write_string(name)
      if subs is Some(ss) {
        for x in ss {
          buf.write_string(" ")
          write_expr(x, buf)
        }
      }
      buf.write_string(")")
    }
    SEmpty => buf.write_string("(empty)")
  }
}

///|
pub fn Stmt::sexpr(self : Stmt) -> String {
  let buf = StringBuilder()
  write_stmt(self, buf)
  buf.to_string()
}

///|
fn write_rule(r : Rule, buf : StringBuilder) -> Unit {
  buf.write_string("(rule ")
  match r.pattern {
    PAlways => {
      buf.write_string("(always")
      buf.write_string(") ")
    }
    PExpr(e) => {
      buf.write_string("(pattern ")
      write_expr(e, buf)
      buf.write_string(") ")
    }
    PRange(a, b) => {
      buf.write_string("(range ")
      write_expr(a, buf)
      buf.write_string(" ")
      write_expr(b, buf)
      buf.write_string(") ")
    }
  }
  match r.action {
    None => buf.write_string("-")
    Some(stmts) => {
      buf.write_string("(block")
      for st in stmts {
        buf.write_string(" ")
        write_stmt(st, buf)
      }
      buf.write_string(")")
    }
  }
  buf.write_string(")")
}

///|
pub fn Program::sexpr(self : Program) -> String {
  let buf = StringBuilder()
  buf.write_string("(program")
  for b in self.begin {
    buf.write_string(" (begin")
    for st in b {
      buf.write_string(" ")
      write_stmt(st, buf)
    }
    buf.write_string(")")
  }
  for e in self.end_blocks {
    buf.write_string(" (end")
    for st in e {
      buf.write_string(" ")
      write_stmt(st, buf)
    }
    buf.write_string(")")
  }
  for r in self.rules {
    buf.write_string(" ")
    write_rule(r, buf)
  }
  for key, f in self.funcs {
    buf.write_string(" (func ")
    buf.write_string(f.name)
    buf.write_string(" (")
    let mut first = true
    for p in f.params {
      if !first {
        buf.write_string(" ")
      }
      first = false
      buf.write_string(p)
    }
    buf.write_string(")")
    for st in f.body {
      buf.write_string(" ")
      write_stmt(st, buf)
    }
    if key != f.name {
      buf.write_string(" key=")
      buf.write_string(key)
    }
    buf.write_string(")")
  }
  buf.write_string(")")
  buf.to_string()
}
