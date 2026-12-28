///|
/// Recursive descent parser for POSIX AWK.
///
/// Precedence, from lowest to highest: assignment, `? :`, `||`, `&&`,
/// `in`, `~ !~`, comparisons, concatenation, `+ -`, `* / %`, unary
/// `+ - !`, `^` (right associative), `++ -- $` and primaries.
///
/// `print`/`printf` parse their arguments with `no_gt` set: a top-level
/// `>` ends the argument list and starts a redirection, while a `>`
/// inside parentheses is an ordinary comparison.

///|
pub(all) suberror ParseError {
  ParseError(String)
}

///|
pub struct Parser {
  lexer : Lexer
  mut cur : Token
  ahead : Array[Token]
  mut no_gt : Bool
  fn_names : Map[String, Bool]
}

///|
pub fn Parser::new(source : String) -> Parser {
  Parser::new_locale(source, Locale::c_utf8())
}

///|
pub fn Parser::new_locale(source : String, locale : Locale) -> Parser {
  let lexer = Lexer::new_locale(source, locale)
  let first = lexer.scan()
  { lexer, cur: first, ahead: [], no_gt: false, fn_names: Map([]), }
}

///|
/// Parses a complete AWK program under the C.UTF-8 profile.
pub fn parse_program(source : String) -> Program raise ParseError {
  Parser::new(source).parse_program()
}

///|
/// Parses a complete AWK program under the given locale profile.
pub fn parse_program_locale(
  source : String,
  locale : Locale,
) -> Program raise ParseError {
  Parser::new_locale(source, locale).parse_program()
}

///|
fn Parser::advance(self : Parser) -> Unit {
  if self.ahead.length() > 0 {
    self.cur = self.ahead.remove(0)
  } else {
    self.cur = self.lexer.scan()
  }
}

///|
/// Returns the `n`-th token after the current one (1-based).
fn Parser::peek(self : Parser, n : Int32) -> Token {
  while self.ahead.length() < n {
    self.ahead.push(self.lexer.scan())
  }
  self.ahead[n - 1]
}

///|
fn[T] Parser::fail(self : Parser, msg : String) -> T raise ParseError {
  raise ParseError("line \{self.cur.line}: \{msg}")
}

///|
fn Parser::check_lex_error(self : Parser) -> Unit raise ParseError {
  match self.cur.kind {
    Invalid(msg) => self.fail("lex error: \{msg}")
    _ => ()
  }
}

///|
fn Parser::at(self : Parser, kind : TokenKind) -> Bool {
  self.cur.kind == kind
}

///|
fn Parser::eat(self : Parser, kind : TokenKind) -> Bool {
  if self.cur.kind == kind {
    self.advance()
    true
  } else {
    false
  }
}

///|
fn Parser::expect(
  self : Parser,
  kind : TokenKind,
  what : String,
) -> Unit raise ParseError {
  if self.cur.kind == kind {
    self.advance()
  } else {
    self.fail("expected \{what}")
  }
}

///|
fn is_terminator(kind : TokenKind) -> Bool {
  match kind {
    Newline | Semicolon | Eof | RBrace => true
    _ => false
  }
}

///|
fn Parser::skip_separators(self : Parser) -> Unit {
  while true {
    match self.cur.kind {
      Newline | Semicolon => self.advance()
      _ => break
    }
  }
}

///|
fn Parser::skip_newlines(self : Parser) -> Unit {
  while self.at(Newline) {
    self.advance()
  }
}

///|
/// Consumes the terminator of a simple statement, if present.
fn Parser::end_simple(self : Parser) -> Unit raise ParseError {
  match self.cur.kind {
    Newline | Semicolon => self.advance()
    RBrace | Eof => ()
    _ => self.fail("unexpected token after statement")
  }
}

///|
fn Parser::end_simple_opt(self : Parser) -> Unit {
  match self.cur.kind {
    Newline | Semicolon => self.advance()
    _ => ()
  }
}

///|
pub fn Parser::parse_program(self : Parser) -> Program raise ParseError {
  let begin_blocks : Array[Array[Stmt]] = []
  let end_blocks : Array[Array[Stmt]] = []
  let rules : Array[Rule] = []
  let funcs : Map[String, FuncDef] = Map([])
  while true {
    self.check_lex_error()
    self.skip_separators()
    self.check_lex_error()
    match self.cur.kind {
      Eof => break
      KwBegin => {
        self.advance()
        self.skip_newlines()
        begin_blocks.push(self.parse_block())
      }
      KwEnd => {
        self.advance()
        self.skip_newlines()
        end_blocks.push(self.parse_block())
      }
      KwFunction => {
        let def = self.parse_function()
        if funcs.contains(def.name) {
          self.fail("function \{def.name} redefined")
        }
        funcs[def.name] = def
      }
      LBrace => {
        let body = self.parse_block()
        rules.push({ pattern: PAlways, action: Some(body), })
      }
      _ => {
        let pattern = self.parse_pattern()
        let action = if self.at(LBrace) {
          Some(self.parse_block())
        } else {
          None
        }
        rules.push({ pattern, action, })
      }
    }
  }
  let prog : Program = { begin: begin_blocks, end_blocks, rules, funcs, }
  check_program_context(prog)
  prog
}

///|
fn check_stmt_context(
  stmts : Array[Stmt],
  in_func : Bool,
  special : Int32,
  loop_depth : Int32,
) -> Unit raise ParseError {
  for s in stmts {
    check_one_stmt_context(s, in_func, special, loop_depth)
  }
}

///|
/// `special` is 0 for main rules, 1 for BEGIN, 2 for END. Function context
/// takes precedence over BEGIN/END because a function called from BEGIN is
/// still inside a function.
fn check_one_stmt_context(
  s : Stmt,
  in_func : Bool,
  special : Int32,
  loop_depth : Int32,
) -> Unit raise ParseError {
  match s {
    SBlock(stmts) => check_stmt_context(stmts, in_func, special, loop_depth)
    SIf(_, then_s, else_s) => {
      check_one_stmt_context(then_s, in_func, special, loop_depth)
      match else_s {
        Some(alt) => check_one_stmt_context(alt, in_func, special, loop_depth)
        None => ()
      }
    }
    SWhile(_, body)
    | SDoWhile(body, _)
    | SFor(_, _, _, body)
    | SForIn(_, _, body) =>
      check_one_stmt_context(body, in_func, special, loop_depth + 1)
    SNext =>
      if in_func {
        raise ParseError("next is illegal inside a function")
      } else if special == 1 {
        raise ParseError("illegal break, continue, next or nextfile from BEGIN")
      } else if special == 2 {
        raise ParseError("illegal break, continue, next or nextfile from END")
      }
    SNextFile =>
      if in_func {
        raise ParseError("nextfile is illegal inside a function")
      } else if special == 1 {
        raise ParseError("illegal break, continue, next or nextfile from BEGIN")
      } else if special == 2 {
        raise ParseError("illegal break, continue, next or nextfile from END")
      }
    SBreak =>
      if loop_depth == 0 {
        if special == 1 {
          raise ParseError(
            "illegal break, continue, next or nextfile from BEGIN",
          )
        } else if special == 2 {
          raise ParseError("illegal break, continue, next or nextfile from END")
        } else {
          raise ParseError("break illegal outside of loop")
        }
      }
    SContinue =>
      if loop_depth == 0 {
        if special == 1 {
          raise ParseError(
            "illegal break, continue, next or nextfile from BEGIN",
          )
        } else if special == 2 {
          raise ParseError("illegal break, continue, next or nextfile from END")
        } else {
          raise ParseError("continue illegal outside of loop")
        }
      }
    SReturn(_) => if !in_func { raise ParseError("return not in function") }
    _ => ()
  }
}

///|
fn check_program_context(prog : Program) -> Unit raise ParseError {
  for block in prog.begin {
    check_stmt_context(block, false, 1, 0)
  }
  for block in prog.end_blocks {
    check_stmt_context(block, false, 2, 0)
  }
  for rule in prog.rules {
    match rule.action {
      Some(body) => check_stmt_context(body, false, 0, 0)
      None => ()
    }
  }
  for _, def in prog.funcs {
    check_stmt_context(def.body, true, 0, 0)
  }
}

///|
fn Parser::parse_pattern(self : Parser) -> RulePattern raise ParseError {
  let first = self.parse_expr()
  if self.eat(Comma) {
    self.skip_newlines()
    PRange(first, self.parse_expr())
  } else {
    PExpr(first)
  }
}

///|
fn Parser::parse_function(self : Parser) -> FuncDef raise ParseError {
  self.expect(KwFunction, "'function'")
  let name = match self.cur.kind {
    Ident(n) => {
      self.advance()
      n
    }
    _ => self.fail("expected function name")
  }
  self.fn_names.set(name, true)
  self.expect(LParen, "'('")
  let params : Array[String] = []
  self.skip_newlines()
  while !self.at(RParen) {
    match self.cur.kind {
      Ident(p) => {
        self.advance()
        params.push(p)
      }
      _ => self.fail("expected parameter name")
    }
    self.skip_newlines()
    if !self.eat(Comma) {
      break
    }
    self.skip_newlines()
  }
  self.expect(RParen, "')'")
  self.skip_newlines()
  let body = self.parse_block()
  { name, params, body, }
}

///|
fn Parser::parse_block(self : Parser) -> Array[Stmt] raise ParseError {
  self.expect(LBrace, "'{'")
  let stmts : Array[Stmt] = []
  while true {
    self.check_lex_error()
    self.skip_separators()
    self.check_lex_error()
    match self.cur.kind {
      RBrace => {
        self.advance()
        break
      }
      Eof => self.fail("unterminated block")
      _ => stmts.push(self.parse_statement())
    }
  }
  stmts
}

///|
fn Parser::parse_statement(self : Parser) -> Stmt raise ParseError {
  self.parse_statement_inner() catch {
    ParseError(msg) => raise ParseError(statement_error(msg))
  }
}

///|
/// Onetrueawk's yacc reports every failure inside a statement as "illegal
/// statement"; lexer and regular-expression diagnostics pass through as-is.
fn statement_error(msg : String) -> String {
  if msg.contains("lex error") ||
    msg.contains("illegal statement") ||
    msg.contains("syntax error") ||
    msg.contains("non-terminated") ||
    msg.contains("nonterminated") ||
    msg.contains("newline in regular expression") ||
    msg.contains("can't use function") {
    return msg
  }
  let cs = msg.to_array()
  let mut i = 0
  if cs.length() > 5 &&
    cs[0] == 'l' &&
    cs[1] == 'i' &&
    cs[2] == 'n' &&
    cs[3] == 'e' &&
    cs[4] == ' ' {
    i = 5
    while i < cs.length() && cs[i] >= '0' && cs[i] <= '9' {
      i = i + 1
    }
    if i + 1 < cs.length() && cs[i] == ':' && cs[i + 1] == ' ' {
      let head = String::from_array(cs[0:i + 2])
      return head + "illegal statement"
    }
  }
  "illegal statement"
}

///|
fn Parser::parse_statement_inner(self : Parser) -> Stmt raise ParseError {
  self.check_lex_error()
  match self.cur.kind {
    LBrace => SBlock(self.parse_block())
    KwIf => self.parse_if()
    KwWhile => {
      self.advance()
      self.expect(LParen, "'('")
      let cond = self.parse_expr()
      self.expect(RParen, "')'")
      self.skip_newlines()
      SWhile(cond, self.parse_statement())
    }
    KwDo => {
      self.advance()
      self.skip_newlines()
      let body = self.parse_statement()
      self.skip_newlines()
      self.expect(KwWhile, "'while'")
      self.expect(LParen, "'('")
      let cond = self.parse_expr()
      self.expect(RParen, "')'")
      self.end_simple_opt()
      SDoWhile(body, cond)
    }
    KwFor => self.parse_for()
    KwBreak => {
      self.advance()
      self.end_simple()
      SBreak
    }
    KwContinue => {
      self.advance()
      self.end_simple()
      SContinue
    }
    KwNext => {
      self.advance()
      self.end_simple()
      SNext
    }
    KwNextFile => {
      self.advance()
      self.end_simple()
      SNextFile
    }
    KwExit => {
      self.advance()
      let arg = if is_terminator(self.cur.kind) {
        None
      } else {
        Some(self.parse_expr())
      }
      self.end_simple()
      SExit(arg)
    }
    KwReturn => {
      self.advance()
      let arg = if is_terminator(self.cur.kind) {
        None
      } else {
        Some(self.parse_expr())
      }
      self.end_simple()
      SReturn(arg)
    }
    KwDelete => self.parse_delete()
    KwPrint => self.parse_print(false)
    KwPrintf => self.parse_print(true)
    Semicolon => {
      self.advance()
      SEmpty
    }
    _ => {
      let expr = self.parse_expr()
      self.end_simple()
      SExpr(expr)
    }
  }
}

///|
fn Parser::parse_if(self : Parser) -> Stmt raise ParseError {
  self.expect(KwIf, "'if'")
  self.expect(LParen, "'('")
  let cond = self.parse_expr()
  self.expect(RParen, "')'")
  self.skip_newlines()
  let then_branch = self.parse_statement()
  self.skip_newlines()
  let else_branch = if self.at(KwElse) {
    self.advance()
    self.skip_newlines()
    Some(self.parse_statement())
  } else {
    None
  }
  SIf(cond, then_branch, else_branch)
}

///|
fn Parser::looks_like_for_in(self : Parser) -> Bool {
  match self.cur.kind {
    Ident(_) => {
      if self.peek(1).kind != KwIn {
        return false
      }
      match self.peek(2).kind {
        Ident(_) => self.peek(3).kind == RParen
        _ => false
      }
    }
    _ => false
  }
}

///|
fn Parser::parse_for(self : Parser) -> Stmt raise ParseError {
  self.expect(KwFor, "'for'")
  self.expect(LParen, "'('")
  self.skip_newlines()
  if self.looks_like_for_in() {
    let key = match self.cur.kind {
      Ident(n) => n
      _ => ""
    }
    self.advance()
    self.advance() // `in`
    let arr = match self.cur.kind {
      Ident(n) => n
      _ => ""
    }
    self.advance()
    self.expect(RParen, "')'")
    self.skip_newlines()
    return SForIn(key, arr, self.parse_statement())
  }
  let init = if self.at(Semicolon) { None } else { Some(self.parse_expr()) }
  self.expect(Semicolon, "';'")
  self.skip_newlines()
  let cond = if self.at(Semicolon) { None } else { Some(self.parse_expr()) }
  self.expect(Semicolon, "';'")
  self.skip_newlines()
  let incr = if self.at(RParen) { None } else { Some(self.parse_expr()) }
  self.expect(RParen, "')'")
  self.skip_newlines()
  SFor(init, cond, incr, self.parse_statement())
}

///|
fn Parser::parse_delete(self : Parser) -> Stmt raise ParseError {
  self.expect(KwDelete, "'delete'")
  let paren = self.eat(LParen)
  let name = match self.cur.kind {
    Ident(n) => {
      self.advance()
      n
    }
    _ => self.fail("expected array name after 'delete'")
  }
  let subs = if self.at(LBracket) {
    Some(self.parse_subscripts())
  } else {
    None
  }
  if paren {
    self.expect(RParen, "')'")
  }
  self.end_simple()
  SDelete(name, subs)
}

///|
fn Parser::parse_print(
  self : Parser,
  is_printf : Bool,
) -> Stmt raise ParseError {
  self.advance() // print / printf
  let args : Array[Expr] = []
  let starts_redirect = match self.cur.kind {
    GtOp | Append | Pipe => true
    _ => false
  }
  if !starts_redirect && !is_terminator(self.cur.kind) {
    while true {
      let saved = self.no_gt
      self.no_gt = true
      args.push(self.parse_assign())
      self.no_gt = saved
      if !self.eat(Comma) {
        break
      }
      self.skip_newlines()
    }
  }
  // `print (a, b)` / `printf (fmt, x)` collect the list as a tuple.
  if args.length() == 1 {
    match args[0] {
      ETuple(items) => {
        let flat : Array[Expr] = []
        for item in items {
          flat.push(item)
        }
        args.clear()
        for item in flat {
          args.push(item)
        }
      }
      _ => ()
    }
  }
  let redirect = match self.cur.kind {
    GtOp => {
      self.advance()
      Some(RFile(self.parse_redirect_target()))
    }
    Append => {
      self.advance()
      Some(RAppend(self.parse_redirect_target()))
    }
    Pipe => {
      self.advance()
      Some(RPipe(self.parse_redirect_target()))
    }
    _ => None
  }
  self.end_simple()
  if is_printf {
    SPrintf(args, redirect)
  } else {
    SPrint(args, redirect)
  }
}

///|
fn Parser::parse_redirect_target(self : Parser) -> Expr raise ParseError {
  let saved = self.no_gt
  self.no_gt = false
  let target = self.parse_concat()
  self.no_gt = saved
  target
}

///|
fn Parser::parse_expr(self : Parser) -> Expr raise ParseError {
  self.parse_assign()
}

///|
fn Parser::parse_assign(self : Parser) -> Expr raise ParseError {
  let left = self.parse_pipe_getline()
  let op = match self.cur.kind {
    Assign => Some(ASet)
    AddAssign => Some(AAdd)
    SubAssign => Some(ASub)
    MulAssign => Some(AMul)
    DivAssign => Some(ADiv)
    ModAssign => Some(AMod)
    PowAssign => Some(APow)
    _ => None
  }
  match op {
    Some(op) => {
      self.advance()
      self.skip_newlines()
      if !is_lvalue(left) {
        self.fail("assignment to non-lvalue")
      }
      EAssign(op, left, self.parse_assign())
    }
    None => left
  }
}

///|
fn Parser::parse_pipe_getline(self : Parser) -> Expr raise ParseError {
  let mut expr = self.parse_ternary()
  while self.at(Pipe) && self.peek(1).kind == KwGetline {
    self.advance() // |
    self.advance() // getline
    let target = self.parse_getline_target()
    expr = EGetline(GPipe(expr), target)
  }
  expr
}

///|
fn Parser::parse_ternary(self : Parser) -> Expr raise ParseError {
  let cond = self.parse_or()
  if self.eat(Question) {
    self.skip_newlines()
    let a = self.parse_ternary()
    self.expect(Colon, "':'")
    self.skip_newlines()
    let b = self.parse_ternary()
    ETernary(cond, a, b)
  } else {
    cond
  }
}

///|
fn Parser::parse_or(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_and()
  while self.eat(OrOr) {
    self.skip_newlines()
    left = EOr(left, self.parse_and())
  }
  left
}

///|
fn Parser::parse_and(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_in()
  while self.eat(AndAnd) {
    self.skip_newlines()
    left = EAnd(left, self.parse_in())
  }
  left
}

///|
fn Parser::parse_in(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_match()
  while self.eat(KwIn) {
    let name = match self.cur.kind {
      Ident(n) => {
        self.advance()
        n
      }
      _ => self.fail("expected array name after 'in'")
    }
    left = EIn(left, name)
  }
  left
}

///|
fn Parser::parse_match(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_relational()
  while true {
    let op = match self.cur.kind {
      Match => Some(OpMatch)
      NotMatch => Some(OpNotMatch)
      _ => None
    }
    match op {
      Some(op) => {
        self.advance()
        match self.cur.kind {
          Regex(r) => {
            // A regex literal is a complete right operand: onetrueawk
            // reduces `pattern ~ reg_expr` immediately, so a following
            // `!$2` concatenates with the match result instead of the
            // regex.
            self.advance()
            let _checked : Regex = Regex::compile_locale(r, self.lexer.locale) catch {
              RegexError(msg) => self.fail(msg)
            }
            left = EBinary(op, left, ERegex(r))
            while starts_expr(self.cur.kind) {
              left = EBinary(OpConcat, left, self.parse_additive())
            }
          }
          _ => left = EBinary(op, left, self.parse_relational())
        }
      }
      None => break
    }
  }
  left
}

///|
fn Parser::parse_relational(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_concat()
  while true {
    let op = match self.cur.kind {
      LtOp => Some(OpLt)
      LeOp => Some(OpLe)
      GtOp => if self.no_gt { None } else { Some(OpGt) }
      GeOp => Some(OpGe)
      EqOp => Some(OpEq)
      NeOp => Some(OpNe)
      _ => None
    }
    match op {
      Some(op) => {
        self.advance()
        left = EBinary(op, left, self.parse_concat())
      }
      None => break
    }
  }
  left
}

///|
fn starts_expr(kind : TokenKind) -> Bool {
  match kind {
    Number(_)
    | Str(_)
    | Regex(_)
    | Ident(_)
    | Dollar
    | LParen
    | Not
    | Incr
    | Decr => true
    _ => false
  }
}

///|
fn Parser::parse_concat(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_additive()
  while starts_expr(self.cur.kind) {
    left = EBinary(OpConcat, left, self.parse_additive())
  }
  left
}

///|
fn Parser::parse_additive(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_multiplicative()
  while true {
    match self.cur.kind {
      Plus => {
        self.advance()
        left = EBinary(OpAdd, left, self.parse_multiplicative())
      }
      Minus => {
        self.advance()
        left = EBinary(OpSub, left, self.parse_multiplicative())
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::parse_multiplicative(self : Parser) -> Expr raise ParseError {
  let mut left = self.parse_unary()
  while true {
    match self.cur.kind {
      Star => {
        self.advance()
        left = EBinary(OpMul, left, self.parse_unary())
      }
      Slash => {
        self.advance()
        left = EBinary(OpDiv, left, self.parse_unary())
      }
      Percent => {
        self.advance()
        left = EBinary(OpMod, left, self.parse_unary())
      }
      _ => break
    }
  }
  left
}

///|
fn Parser::parse_unary(self : Parser) -> Expr raise ParseError {
  match self.cur.kind {
    Plus => {
      self.advance()
      EUnary(UPos, self.parse_unary())
    }
    Minus => {
      self.advance()
      EUnary(UNeg, self.parse_unary())
    }
    Not => {
      self.advance()
      EUnary(UNot, self.parse_unary())
    }
    _ => self.parse_power()
  }
}

///|
/// `^` is right associative and binds tighter than unary minus on the
/// left (`-2^2` is `-(2^2)`) but allows a unary operator on the right
/// (`2^-3`).
fn Parser::parse_power(self : Parser) -> Expr raise ParseError {
  let base = self.parse_postfix()
  if self.eat(Caret) {
    EBinary(OpPow, base, self.parse_unary())
  } else {
    base
  }
}

///|
fn Parser::parse_postfix(self : Parser) -> Expr raise ParseError {
  // onetrueawk's grammar only allows one postfix operator per `var`. A
  // second `++`/`--` cannot attach to the result and instead starts a new
  // concatenated term: `$1++++$2` is `($1++) (++$2)`.
  let expr = self.parse_primary()
  match self.cur.kind {
    Incr => {
      self.advance()
      EPostIncr(expr)
    }
    Decr => {
      self.advance()
      EPostDecr(expr)
    }
    _ => expr
  }
}

///|
fn is_lvalue(expr : Expr) -> Bool {
  match expr {
    EVar(_) | EField(_) | EIndex(_, _) => true
    _ => false
  }
}

///|
fn is_builtin_name(name : String) -> Bool {
  match name {
    "length"
    | "substr"
    | "index"
    | "split"
    | "sub"
    | "gsub"
    | "match"
    | "sprintf"
    | "sin"
    | "cos"
    | "atan2"
    | "exp"
    | "log"
    | "sqrt"
    | "int"
    | "rand"
    | "srand"
    | "tolower"
    | "toupper"
    | "system"
    | "close"
    | "fflush" => true
    _ => false
  }
}

///|
fn Parser::parse_primary(self : Parser) -> Expr raise ParseError {
  self.check_lex_error()
  match self.cur.kind {
    Number(v) => {
      self.advance()
      ENum(v)
    }
    Str(s) => {
      self.advance()
      EStr(s)
    }
    Regex(r) => {
      self.advance()
      let _checked : Regex = Regex::compile_locale(r, self.lexer.locale) catch {
        RegexError(msg) => self.fail(msg)
      }
      ERegex(r)
    }
    Ident(name) => self.parse_ident_or_call(name)
    Dollar => {
      self.advance()
      EField(self.parse_field_operand())
    }
    LParen => self.parse_group()
    Incr => {
      self.advance()
      let operand = self.parse_postfix()
      if !is_lvalue(operand) {
        self.fail("'++' requires an lvalue")
      }
      EPreIncr(operand)
    }
    Decr => {
      self.advance()
      let operand = self.parse_postfix()
      if !is_lvalue(operand) {
        self.fail("'--' requires an lvalue")
      }
      EPreDecr(operand)
    }
    KwGetline => self.parse_getline()
    _ => {
      self.check_lex_error()
      self.fail("unexpected token in expression")
    }
  }
}

///|
fn Parser::parse_group(self : Parser) -> Expr raise ParseError {
  self.expect(LParen, "'('")
  let saved = self.no_gt
  self.no_gt = false
  let first = self.parse_expr()
  let items : Array[Expr] = [first]
  while self.eat(Comma) {
    self.skip_newlines()
    items.push(self.parse_expr())
  }
  self.expect(RParen, "')'")
  self.no_gt = saved
  if items.length() == 1 {
    items[0]
  } else {
    ETuple(items)
  }
}

///|
fn Parser::parse_ident_or_call(
  self : Parser,
  name : String,
) -> Expr raise ParseError {
  let ident = self.cur
  self.advance()
  match self.cur.kind {
    LParen => {
      let adjacent = self.cur.start == ident.end
      if adjacent || is_builtin_name(name) {
        self.advance()
        let saved = self.no_gt
        self.no_gt = false
        let args : Array[Expr] = []
        self.skip_newlines()
        if !self.at(RParen) {
          while true {
            args.push(self.parse_expr())
            if !self.eat(Comma) {
              break
            }
            self.skip_newlines()
          }
        }
        self.expect(RParen, "')'")
        self.no_gt = saved
        match name {
          "substr" =>
            if args.length() < 2 || args.length() > 3 {
              self.fail("substr() expects two or three arguments")
            }
          "index" => {
            if args.length() != 2 {
              self.fail("index() expects two arguments")
            }
            if args[1] is ERegex(_) {
              self.fail("index() doesn't permit regular expressions")
            }
          }
          "match" =>
            if args.length() != 2 {
              self.fail("match() expects two arguments")
            }
          "split" => {
            if args.length() < 2 || args.length() > 3 {
              self.fail("split() expects two or three arguments")
            }
            if !(args[1] is EVar(_)) {
              self.fail("split() second argument must be a variable name")
            }
          }
          "sub" | "gsub" => {
            if args.length() < 2 || args.length() > 3 {
              self.fail("sub/gsub expects two or three arguments")
            }
            if args.length() == 3 {
              match args[2] {
                EVar(_) | EField(_) | EIndex(_, _) => ()
                _ => self.fail("syntax error")
              }
            }
          }
          "sprintf" =>
            if args.length() == 0 {
              self.fail("sprintf() expects a format argument")
            }
          "close" =>
            if args.length() != 1 {
              self.fail("close() expects one argument")
            }
          _ => ()
        }
        ECall(name, args)
      } else {
        // `f (x)` is the variable `f` concatenated with a group.
        EVar(name)
      }
    }
    LBracket => {
      if self.fn_names.contains(name) {
        self.fail("can't use function \{name} as array")
      }
      EIndex(name, self.parse_subscripts())
    }
    _ => if name == "length" { ECall(name, []) } else { EVar(name) }
  }
}

///|
fn Parser::parse_subscripts(self : Parser) -> Array[Expr] raise ParseError {
  self.expect(LBracket, "'['")
  let saved = self.no_gt
  self.no_gt = false
  let subs : Array[Expr] = []
  self.skip_newlines()
  while !self.at(RBracket) {
    subs.push(self.parse_expr())
    self.skip_newlines()
    if !self.eat(Comma) {
      break
    }
    self.skip_newlines()
  }
  self.expect(RBracket, "']'")
  self.no_gt = saved
  subs
}

///|
fn Parser::parse_field_operand(self : Parser) -> Expr raise ParseError {
  self.check_lex_error()
  match self.cur.kind {
    Dollar => {
      self.advance()
      EField(self.parse_field_operand())
    }
    Ident(name) => {
      self.advance()
      match self.cur.kind {
        // onetrueawk's lexer turns `$name` (no subscripts) into an atomic
        // IVAR so a following ++ applies to the field, but `$name[...]`
        // becomes `$(name[...])` and the yacc conflict shifts ++ into the
        // subscripted term: `$f[1]++` is `$(f[1]++)`.
        LBracket => {
          let elem = EIndex(name, self.parse_subscripts())
          match self.cur.kind {
            Incr => {
              self.advance()
              EPostIncr(elem)
            }
            Decr => {
              self.advance()
              EPostDecr(elem)
            }
            _ => elem
          }
        }
        _ => EVar(name)
      }
    }
    Number(v) => {
      self.advance()
      ENum(v)
    }
    Str(s) => {
      self.advance()
      EStr(s)
    }
    LParen => self.parse_group()
    Incr => {
      self.advance()
      EPreIncr(self.parse_field_operand())
    }
    Decr => {
      self.advance()
      EPreDecr(self.parse_field_operand())
    }
    Minus => {
      self.advance()
      EUnary(UNeg, self.parse_field_operand())
    }
    Plus => {
      self.advance()
      EUnary(UPos, self.parse_field_operand())
    }
    Not => {
      self.advance()
      EUnary(UNot, self.parse_field_operand())
    }
    _ => {
      self.check_lex_error()
      self.fail("unexpected token after '$'")
    }
  }
}

///|
fn Parser::parse_getline_target(self : Parser) -> Expr? raise ParseError {
  match self.cur.kind {
    Ident(name) => {
      self.advance()
      match self.cur.kind {
        LBracket => Some(EIndex(name, self.parse_subscripts()))
        _ => Some(EVar(name))
      }
    }
    Dollar => {
      self.advance()
      Some(EField(self.parse_field_operand()))
    }
    _ => None
  }
}

///|
fn Parser::parse_getline(self : Parser) -> Expr raise ParseError {
  self.expect(KwGetline, "'getline'")
  let target = self.parse_getline_target()
  if self.eat(LtOp) {
    let saved = self.no_gt
    self.no_gt = false
    let file = self.parse_concat()
    self.no_gt = saved
    EGetline(GFile(file), target)
  } else {
    EGetline(GMain, target)
  }
}
