///|
/// Runtime errors and control-flow signals.
///
/// `next`, `exit`, `break`, `continue` and `return` travel as exceptions so
/// that user functions and nested blocks propagate them naturally; the
/// evaluator catches each one at the construct that owns it.
pub(all) suberror AwkError {
  AwkError(String)
  ExitSignal(Int32)
  NextSignal
  NextFileSignal
  BreakSignal
  ContinueSignal
  ReturnSignal(Value)
}

///|
priv struct Frame {
  scalars : Map[String, Value]
  array_refs : Map[String, String]
  /// Parameters passed from a possibly-array global; activated on first use.
  lazy_refs : Map[String, String]
  params : Map[String, Bool]
}

///|
priv struct RedirectBuf {
  content : StringBuilder
  append : Bool
  /// Characters already copied to disk by an append-mode sync.
  mut written : Int32
  /// Buffered characters not yet written through `handle`.
  mut pending : Int32
  /// Whether the buffer has been written to disk at least once.
  mut synced : Bool
  handle : RedirectHandle?
}

///|
priv struct PipeState {
  id : Int32
  cmd : String
  mut closed : Bool
  mut status : Int32
}

///|
fn PipeState::finish_reader(self : PipeState) -> Int32 {
  if !self.closed {
    self.closed = true
    self.status = close_command_reader(self.id)
  }
  self.status
}

///|
priv enum InputSource {
  MemSrc
  StdinSrc
  FileSrc
  PipeSrc(PipeState)
}

///|
priv struct InputStream {
  mut chars : Array[Char]
  mut offset : Int32
  mut pending : Array[Byte]
  mut eof : Bool
  source : InputSource
  mut fd : Int32
  label : String
}

///|
fn memory_input_stream(content : String) -> InputStream {
  {
    chars: content.to_array(),
    offset: 0,
    pending: [],
    eof: true,
    source: MemSrc,
    fd: -1,
    label: "",
  }
}

///|
fn make_stdin_stream() -> InputStream {
  {
    chars: [],
    offset: 0,
    pending: [],
    eof: false,
    source: StdinSrc,
    fd: -1,
    label: "-",
  }
}

///|
fn file_input_stream(fd : Int32, name : String) -> InputStream {
  {
    chars: [],
    offset: 0,
    pending: [],
    eof: false,
    source: FileSrc,
    fd,
    label: name,
  }
}

///|
fn pipe_input_stream(p : PipeState) -> InputStream {
  {
    chars: [],
    offset: 0,
    pending: [],
    eof: false,
    source: PipeSrc(p),
    fd: -1,
    label: p.cmd,
  }
}

///|
fn close_stream_fd(stream : InputStream) -> Unit {
  if stream.fd >= 0 {
    close_input_file(stream.fd) |> ignore
    stream.fd = -1
  }
}

///|
priv enum LValue {
  LVar(String)
  LField(Int32)
  LElem(String, String)
}

///|
struct Interp {
  prog : Program
  globals : Map[String, Value]
  arrays : Map[String, Map[String, Value]]
  frames : Array[Frame]
  mut local_seq : Int32
  mut record : String
  mut fields : Array[String]
  mut fields_valid : Bool
  mut record_valid : Bool
  mut record_ofs : String
  mut fpat_active : Bool
  mut seen_file_operand : Bool
  out_buf : StringBuilder
  mut out_pending : Int32
  stream_stdout : Bool
  redirs : Map[String, RedirectBuf]
  file_streams : Map[String, InputStream]
  pipe_streams : Map[String, InputStream]
  pipe_writers : Map[String, Int32]
  regex_cache : Map[String, Regex]
  mut arg_index : Int32
  mut stdin_override : String?
  mut stdin_stream : InputStream?
  mut stdin_used : Bool
  mut main_stream : InputStream?
  mut exit_code : Int32
  range_active : Array[Bool]
  mut rng_state : UInt64
  mut rand_seed : Double
  locale : Locale
}

///|
pub fn Interp::new(
  program : Program,
  operands : Array[String],
  argv0~ : String = "moonawk",
  locale~ : Locale = Locale::from_env(),
  stream_stdout~ : Bool = false,
) -> Interp {
  let globals : Map[String, Value] = Map([])
  globals.set("FS", VStr(" "))
  globals.set("RS", VStr("\n"))
  globals.set("OFS", VStr(" "))
  globals.set("ORS", VStr("\n"))
  globals.set("SUBSEP", VStr("\u{1C}"))
  globals.set("CONVFMT", VStr("%.6g"))
  globals.set("OFMT", VStr("%.6g"))
  globals.set("NR", VNum(0.0))
  globals.set("FNR", VNum(0.0))
  globals.set("FILENAME", VStr(""))
  globals.set("RSTART", VNum(0.0))
  globals.set("RLENGTH", VNum(0.0))
  let arrays : Map[String, Map[String, Value]] = Map([])
  let argv : Map[String, Value] = Map([])
  argv.set("0", VStr(argv0))
  let mut i = 0
  while i < operands.length() {
    argv.set((i + 1).to_string(), VStr(operands[i]))
    i = i + 1
  }
  arrays.set("ARGV", argv)
  globals.set("ARGC", VNum((operands.length() + 1).to_double()))
  let environ : Map[String, Value] = Map([])
  for k, v in @env.get_env_vars() {
    environ.set(k, VStr(v))
  }
  arrays.set("ENVIRON", environ)
  let rules = program.rules
  let range_active : Array[Bool] = []
  let mut r = 0
  while r < rules.length() {
    range_active.push(false)
    r = r + 1
  }
  {
    prog: program,
    globals,
    arrays,
    frames: [],
    local_seq: 0,
    record: "",
    fields: [],
    fields_valid: false,
    record_valid: true,
    record_ofs: " ",
    fpat_active: false,
    seen_file_operand: false,
    out_buf: StringBuilder(),
    out_pending: 0,
    stream_stdout,
    redirs: Map([]),
    file_streams: Map([]),
    pipe_streams: Map([]),
    pipe_writers: Map([]),
    regex_cache: Map([]),
    arg_index: 1,
    stdin_override: None,
    stdin_stream: None,
    stdin_used: false,
    main_stream: None,
    exit_code: 0,
    range_active,
    rng_state: mix64((1.0 : Double).reinterpret_as_uint64()),
    rand_seed: 1.0,
    locale,
  }
}

///|
pub fn Interp::set_stdin(self : Interp, content : String) -> Unit {
  self.stdin_override = Some(content)
  self.stdin_stream = Some(memory_input_stream(content))
}

///|
/// Shared stdin source: bare `getline`, main-input `-`, `getline < "-"`, and
/// `getline < "/dev/stdin"` all read from the same sequential position.
fn Interp::get_stdin_stream(self : Interp) -> InputStream {
  match self.stdin_stream {
    Some(s) => s
    None => {
      let s = match self.stdin_override {
        Some(content) => memory_input_stream(content)
        None => make_stdin_stream()
      }
      self.stdin_stream = Some(s)
      s
    }
  }
}

///|
pub fn Interp::assign_global(
  self : Interp,
  name : String,
  text : String,
) -> Unit raise AwkError {
  self.set_var(name, v_input(text, radix=self.locale.radix))
}

///|
pub fn Interp::output(self : Interp) -> String {
  self.out_buf.to_string()
}

///|
pub fn Interp::exit_code(self : Interp) -> Int32 {
  self.exit_code
}

///|
pub fn Interp::convfmt(self : Interp) -> String {
  match self.globals.get("CONVFMT") {
    Some(v) => v.to_str("%.6g", radix=self.locale.radix)
    None => "%.6g"
  }
}

///|
pub fn Interp::ofmt(self : Interp) -> String {
  match self.globals.get("OFMT") {
    Some(v) => v.to_str("%.6g", radix=self.locale.radix)
    None => "%.6g"
  }
}

///|
pub fn Interp::subsep(self : Interp) -> String {
  match self.globals.get("SUBSEP") {
    Some(v) => v.to_str(self.convfmt(), radix=self.locale.radix)
    None => "\u{1C}"
  }
}

///|
fn Interp::get_global_str(
  self : Interp,
  name : String,
  default : String,
) -> String {
  match self.globals.get(name) {
    Some(v) => v.to_str(self.convfmt(), radix=self.locale.radix)
    None => default
  }
}

///|
fn Interp::top_frame(self : Interp) -> Frame? {
  if self.frames.length() > 0 {
    Some(self.frames[self.frames.length() - 1])
  } else {
    None
  }
}

///|
fn Interp::array_by_name(self : Interp, name : String) -> Map[String, Value] {
  match self.arrays.get(name) {
    Some(m) => m
    None => {
      let m : Map[String, Value] = Map([])
      self.arrays.set(name, m)
      m
    }
  }
}

///|
fn Interp::known_array_name(self : Interp, name : String) -> String? {
  match self.top_frame() {
    Some(f) =>
      match f.array_refs.get(name) {
        Some(actual) => Some(actual)
        None =>
          if f.scalars.contains(name) || f.params.contains(name) {
            None
          } else if self.arrays.contains(name) {
            Some(name)
          } else {
            None
          }
      }
    None => if self.arrays.contains(name) { Some(name) } else { None }
  }
}

///|
/// Hidden function-local arrays carry a "\u{1F}loc<seq>\u{1F}" prefix;
/// diagnostics should name the variable the program actually used.
fn array_display_name(name : String) -> String {
  let cs = name.to_array()
  if cs.length() > 0 && cs[0] == '\u{1F}' {
    let mut i = 1
    while i < cs.length() && cs[i] != '\u{1F}' {
      i = i + 1
    }
    if i < cs.length() {
      return String::from_array(cs[i + 1:])
    }
  }
  name
}

///|
fn Interp::has_scalar(self : Interp, name : String) -> Bool {
  let local_hit = match self.top_frame() {
    Some(f) =>
      f.scalars.contains(name) ||
      f.lazy_refs.contains(name) ||
      f.params.contains(name)
    None => false
  }
  local_hit || self.globals.contains(name)
}

///|
fn Interp::get_var(self : Interp, name : String) -> Value raise AwkError {
  match self.top_frame() {
    Some(f) => {
      match f.scalars.get(name) {
        Some(v) => return v
        None => ()
      }
      match f.array_refs.get(name) {
        Some(actual) =>
          raise AwkError(
            "can't read value of \{array_display_name(actual)}; it's an array name.",
          )
        None => ()
      }
      match f.lazy_refs.get(name) {
        Some(target) => {
          if self.arrays.contains(target) {
            raise AwkError(
              "can't read value of \{array_display_name(target)}; it's an array name.",
            )
          }
          let v = match self.globals.get(target) {
            Some(x) => x
            None => VUninit
          }
          f.scalars.set(name, v)
          return v
        }
        None => ()
      }
      if f.params.contains(name) {
        f.scalars.set(name, VUninit)
        return VUninit
      }
    }
    None => ()
  }
  if name == "NF" {
    return VNum(self.field_count().to_double())
  }
  if self.arrays.contains(name) {
    raise AwkError("can't read value of \{name}; it's an array name.")
  }
  match self.globals.get(name) {
    Some(v) => v
    None => VUninit
  }
}

///|
fn Interp::set_var(
  self : Interp,
  name : String,
  v : Value,
) -> Unit raise AwkError {
  match self.top_frame() {
    Some(f) => {
      if f.scalars.contains(name) {
        f.scalars.set(name, v)
        return
      }
      match f.array_refs.get(name) {
        Some(actual) =>
          raise AwkError(
            "can't assign to \{array_display_name(actual)}; it's an array name.",
          )
        None => ()
      }
      if f.lazy_refs.contains(name) || f.params.contains(name) {
        f.scalars.set(name, v)
        return
      }
    }
    None => ()
  }
  if name == "NF" {
    self.set_nf(v)
    return
  }
  if self.arrays.contains(name) {
    raise AwkError("can't assign to \{name}; it's an array name.")
  }
  if name == "FS" {
    self.fpat_active = false
  } else if name == "FPAT" {
    self.fpat_active = true
  }
  self.globals.set(name, v)
}

///|
fn Interp::array_ref(
  self : Interp,
  name : String,
) -> Map[String, Value] raise AwkError {
  match self.top_frame() {
    Some(f) => {
      match f.array_refs.get(name) {
        Some(actual) => return self.array_by_name(actual)
        None => ()
      }
      if f.scalars.contains(name) {
        raise AwkError("can't use scalar '\{name}' as array")
      }
      match f.lazy_refs.get(name) {
        Some(target) => {
          let m = self.array_by_name(target)
          f.array_refs.set(name, target)
          return m
        }
        None => ()
      }
      if f.params.contains(name) {
        let hidden = "\u{1F}loc\{self.local_seq}\u{1F}\{name}"
        self.local_seq = self.local_seq + 1
        let m : Map[String, Value] = Map([])
        self.arrays.set(hidden, m)
        f.array_refs.set(name, hidden)
        return m
      }
    }
    None => ()
  }
  if name == "NF" {
    raise AwkError("can't use NF as array")
  }
  if self.globals.contains(name) {
    raise AwkError("can't use scalar '\{name}' as array")
  }
  self.array_by_name(name)
}

///|
fn Interp::field_count(self : Interp) -> Int32 raise AwkError {
  self.ensure_fields()
  self.fields.length()
}

///|
fn Interp::ensure_fields(self : Interp) -> Unit raise AwkError {
  if !self.fields_valid {
    self.fields = self.split_record_fields(self.record)
    self.fields_valid = true
  }
}

///|
fn Interp::split_record_fields(
  self : Interp,
  text : String,
) -> Array[String] raise AwkError {
  if self.fpat_active {
    let fpat = self.get_global_str("FPAT", "")
    if fpat != "" {
      return self.split_fpat(text, fpat)
    }
  }
  let fs = self.get_global_str("FS", " ")
  let paragraph = self.get_global_str("RS", "\n") == ""
  self.split_fields(text, fs, paragraph, false)
}

///|
fn Interp::split_fpat(
  self : Interp,
  text : String,
  pat : String,
) -> Array[String] raise AwkError {
  let out : Array[String] = []
  let chars = text.to_array()
  let n = chars.length()
  if n == 0 {
    return out
  }
  let re = self.compile_regex(pat)
  let engine = re.engine_on(chars)
  let mut pos = 0
  while pos < n {
    match re.find_in(engine, pos) {
      None => break
      Some((s, e)) =>
        if e > s {
          out.push(String::from_array(chars[s:e]))
          pos = e
        } else {
          pos = s + 1
        }
    }
  }
  out
}

///|
fn Interp::ensure_record(self : Interp) -> Unit {
  if !self.record_valid {
    let ofs = self.record_ofs
    let sb = StringBuilder()
    let mut i = 0
    while i < self.fields.length() {
      if i > 0 {
        sb.write_string(ofs)
      }
      sb.write_string(self.fields[i])
      i = i + 1
    }
    self.record = sb.to_string()
    self.record_valid = true
  }
}

///|
fn Interp::set_record(self : Interp, rec : String) -> Unit raise AwkError {
  self.record = rec
  self.record_ofs = self.get_global_str("OFS", " ")
  self.fields = self.split_record_fields(rec)
  self.fields_valid = true
  self.record_valid = true
}

///|
fn Interp::get_field(self : Interp, n : Int32) -> Value raise AwkError {
  if n == 0 {
    self.ensure_record()
    v_input(self.record, radix=self.locale.radix)
  } else {
    self.ensure_fields()
    if n <= self.fields.length() {
      v_input(self.fields[n - 1], radix=self.locale.radix)
    } else {
      VStr("")
    }
  }
}

///|
fn Interp::set_field(
  self : Interp,
  n : Int32,
  v : Value,
) -> Unit raise AwkError {
  if n < 0 {
    raise AwkError("negative field index")
  }
  if n == 0 {
    self.set_record(v.to_str(self.convfmt(), radix=self.locale.radix))
  } else {
    self.ensure_fields()
    while self.fields.length() < n {
      self.fields.push("")
    }
    self.fields[n - 1] = v.to_str(self.convfmt(), radix=self.locale.radix)
    self.record_valid = false
    self.record_ofs = self.get_global_str("OFS", " ")
  }
}

///|
fn Interp::set_nf(self : Interp, v : Value) -> Unit raise AwkError {
  let d = v.to_num(radix=self.locale.radix)
  if d < 0.0 {
    raise AwkError("negative value assigned to NF")
  }
  let count = d.to_int64().to_int()
  self.ensure_fields()
  while self.fields.length() > count {
    self.fields.pop() |> ignore
  }
  while self.fields.length() < count {
    self.fields.push("")
  }
  self.record_valid = false
  self.record_ofs = self.get_global_str("OFS", " ")
  self.fields_valid = true
}

///|
fn Interp::subscript_key(
  self : Interp,
  subs : Array[Expr],
) -> String raise AwkError {
  let convfmt = self.convfmt()
  let subsep = self.subsep()
  if subs.length() == 1 {
    return self.eval(subs[0]).to_str(convfmt, radix=self.locale.radix)
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < subs.length() {
    if i > 0 {
      sb.write_string(subsep)
    }
    sb.write_string(self.eval(subs[i]).to_str(convfmt, radix=self.locale.radix))
    i = i + 1
  }
  sb.to_string()
}

///|
fn Interp::eval(self : Interp, e : Expr) -> Value raise AwkError {
  match e {
    ENum(n) => VNum(n)
    EStr(s) => VStr(s)
    ERegex(src) => {
      let re = self.compile_regex(src)
      self.ensure_record()
      VNum(if re.matches(self.record) { 1.0 } else { 0.0 })
    }
    EVar(name) => self.get_var(name)
    EField(ix) => {
      let v = self.eval(ix)
      let idx = v.to_num(radix=self.locale.radix).to_int64()
      if idx < 0L {
        raise AwkError("negative field index")
      }
      if idx > 10000000L {
        raise AwkError("out of range field")
      }
      self.get_field(idx.to_int())
    }
    EIndex(name, subs) => {
      let key = self.subscript_key(subs)
      let m = self.array_ref(name)
      match m.get(key) {
        Some(v) => v
        None => VUninit
      }
    }
    ECall(name, args) => self.call(name, args)
    EUnary(op, x) => {
      let v = self.eval(x)
      match op {
        UNeg => VNum(-v.to_num(radix=self.locale.radix))
        UPos => VNum(v.to_num(radix=self.locale.radix))
        UNot => VNum(if v.is_true(radix=self.locale.radix) { 0.0 } else { 1.0 })
      }
    }
    EBinary(op, l, r) =>
      match op {
        OpMatch | OpNotMatch => {
          let text = self
            .eval(l)
            .to_str(self.convfmt(), radix=self.locale.radix)
          let re = self.regex_of(r)
          let hit = re.matches(text)
          let result = match op {
            OpMatch => hit
            _ => !hit
          }
          VNum(if result { 1.0 } else { 0.0 })
        }
        _ => {
          let a = self.eval(l)
          let b = self.eval(r)
          self.eval_binary(op, a, b)
        }
      }
    EAnd(l, r) =>
      if !self.eval(l).is_true(radix=self.locale.radix) {
        VNum(0.0)
      } else {
        VNum(
          if self.eval(r).is_true(radix=self.locale.radix) {
            1.0
          } else {
            0.0
          },
        )
      }
    EOr(l, r) =>
      if self.eval(l).is_true(radix=self.locale.radix) {
        VNum(1.0)
      } else {
        VNum(
          if self.eval(r).is_true(radix=self.locale.radix) {
            1.0
          } else {
            0.0
          },
        )
      }
    ETernary(c, a, b) =>
      if self.eval(c).is_true(radix=self.locale.radix) {
        self.eval(a)
      } else {
        self.eval(b)
      }
    EAssign(op, target, rhs) => {
      let lv = self.resolve_lvalue(target)
      let value = match op {
        ASet => self.eval(rhs)
        _ => {
          let cur = self.lvalue_get(lv).to_num(radix=self.locale.radix)
          let rv = self.eval(rhs).to_num(radix=self.locale.radix)
          let result = match op {
            AAdd => cur + rv
            ASub => cur - rv
            AMul => cur * rv
            ADiv => {
              if rv == 0.0 {
                raise AwkError("division by zero in /=")
              }
              cur / rv
            }
            AMod => {
              if rv == 0.0 {
                raise AwkError("division by zero in %=")
              }
              cur % rv
            }
            APow => pow_checked(cur, rv)
            _ => @math.pow(cur, rv)
          }
          VNum(result)
        }
      }
      self.lvalue_set(lv, value)
      value
    }
    EPreIncr(target) => {
      let lv = self.resolve_lvalue(target)
      let v = self.lvalue_get(lv).to_num(radix=self.locale.radix) + 1.0
      self.lvalue_set(lv, VNum(v))
      VNum(v)
    }
    EPreDecr(target) => {
      let lv = self.resolve_lvalue(target)
      let v = self.lvalue_get(lv).to_num(radix=self.locale.radix) - 1.0
      self.lvalue_set(lv, VNum(v))
      VNum(v)
    }
    EPostIncr(target) => {
      let lv = self.resolve_lvalue(target)
      let old = self.lvalue_get(lv).to_num(radix=self.locale.radix)
      self.lvalue_set(lv, VNum(old + 1.0))
      VNum(old)
    }
    EPostDecr(target) => {
      let lv = self.resolve_lvalue(target)
      let old = self.lvalue_get(lv).to_num(radix=self.locale.radix)
      self.lvalue_set(lv, VNum(old - 1.0))
      VNum(old)
    }
    EGetline(src, target) => self.exec_getline(src, target)
    EIn(key_expr, name) => {
      let key = match key_expr {
        ETuple(items) => self.subscript_key(items)
        _ => self.eval(key_expr).to_str(self.convfmt(), radix=self.locale.radix)
      }
      let m = self.array_ref(name)
      VNum(if m.contains(key) { 1.0 } else { 0.0 })
    }
    ETuple(_) => raise AwkError("unexpected tuple expression")
  }
}

///|
fn Interp::eval_binary(
  self : Interp,
  op : BinOp,
  a : Value,
  b : Value,
) -> Value raise AwkError {
  match op {
    OpAdd =>
      VNum(
        a.to_num(radix=self.locale.radix) + b.to_num(radix=self.locale.radix),
      )
    OpSub =>
      VNum(
        a.to_num(radix=self.locale.radix) - b.to_num(radix=self.locale.radix),
      )
    OpMul =>
      VNum(
        a.to_num(radix=self.locale.radix) * b.to_num(radix=self.locale.radix),
      )
    OpDiv => {
      let den = b.to_num(radix=self.locale.radix)
      if den == 0.0 {
        raise AwkError("division by zero")
      }
      VNum(a.to_num(radix=self.locale.radix) / den)
    }
    OpMod => {
      let den = b.to_num(radix=self.locale.radix)
      if den == 0.0 {
        raise AwkError("division by zero in mod")
      }
      VNum(a.to_num(radix=self.locale.radix) % den)
    }
    OpPow =>
      VNum(
        pow_checked(
          a.to_num(radix=self.locale.radix),
          b.to_num(radix=self.locale.radix),
        ),
      )
    OpConcat => {
      let convfmt = self.convfmt()
      VStr(
        a.to_str(convfmt, radix=self.locale.radix) +
        b.to_str(convfmt, radix=self.locale.radix),
      )
    }
    OpLt | OpLe | OpGt | OpGe | OpEq | OpNe => {
      let result = match (a, b) {
        (VStr(_), _) | (_, VStr(_)) => {
          let c = a.cmp_locale(b, self.locale, convfmt=self.convfmt())
          match op {
            OpLt => c < 0
            OpLe => c <= 0
            OpGt => c > 0
            OpGe => c >= 0
            OpEq => c == 0
            _ => c != 0
          }
        }
        _ => {
          let x = a.to_num(radix=self.locale.radix)
          let y = b.to_num(radix=self.locale.radix)
          let xn = x.is_nan()
          let yn = y.is_nan()
          if xn || yn {
            match op {
              OpNe => xn && yn
              _ => false
            }
          } else {
            match op {
              OpLt => x < y
              OpLe => x <= y
              OpGt => x > y
              OpGe => x >= y
              OpEq => x == y
              _ => x != y
            }
          }
        }
      }
      VNum(if result { 1.0 } else { 0.0 })
    }
    _ => raise AwkError("bad binary operator")
  }
}

///|
fn Interp::resolve_lvalue(self : Interp, e : Expr) -> LValue raise AwkError {
  match e {
    EVar(name) => LVar(name)
    EField(ix) => {
      let v = self.eval(ix)
      let idx = v.to_num(radix=self.locale.radix).to_int64()
      if idx < 0L {
        raise AwkError("negative field index")
      }
      if idx > 10000000L {
        raise AwkError("out of range field")
      }
      LField(idx.to_int())
    }
    EIndex(name, subs) => {
      let key = self.subscript_key(subs)
      LElem(name, key)
    }
    _ => raise AwkError("assignment to non-lvalue")
  }
}

///|
fn Interp::lvalue_get(self : Interp, lv : LValue) -> Value raise AwkError {
  match lv {
    LVar(name) => self.get_var(name)
    LField(n) => self.get_field(n)
    LElem(name, key) => {
      let m = self.array_ref(name)
      match m.get(key) {
        Some(v) => v
        None => VUninit
      }
    }
  }
}

///|
fn Interp::lvalue_set(
  self : Interp,
  lv : LValue,
  v : Value,
) -> Unit raise AwkError {
  match lv {
    LVar(name) => self.set_var(name, v)
    LField(n) => self.set_field(n, v)
    LElem(name, key) => {
      let m = self.array_ref(name)
      m.set(key, v)
    }
  }
}

///|
fn clear_array(m : Map[String, Value]) -> Unit {
  let keys : Array[String] = []
  for k, _ in m {
    keys.push(k)
  }
  let mut i = 0
  while i < keys.length() {
    m.remove(keys[i]) |> ignore
    i = i + 1
  }
}

///|
fn Interp::exec_stmt(self : Interp, s : Stmt) -> Unit raise AwkError {
  match s {
    SExpr(e) =>
      match e {
        ENum(_) | EStr(_) => raise AwkError("illegal statement")
        _ => self.eval(e) |> ignore
      }
    SPrint(args, redir) => {
      let ofmt = self.ofmt()
      let ofs = self.get_global_str("OFS", " ")
      let sb = StringBuilder()
      if args.length() == 0 {
        sb.write_string(self.get_field(0).to_str(ofmt, radix=self.locale.radix))
      }
      let mut i = 0
      while i < args.length() {
        if i > 0 {
          sb.write_string(ofs)
        }
        sb.write_string(
          self.eval(args[i]).to_str(ofmt, radix=self.locale.radix),
        )
        i = i + 1
      }
      let ors = self.get_global_str("ORS", "\n")
      self.output_redirected(redir, sb.to_string() + ors)
    }
    SPrintf(args, redir) => {
      if args.length() == 0 {
        raise AwkError("printf: no format string")
      }
      let fmt = self
        .eval(args[0])
        .to_str(self.convfmt(), radix=self.locale.radix)
      if format_has_positional_spec(fmt) {
        raise AwkError("'$' not permitted in awk formats")
      }
      let vals : Array[Value] = []
      let mut i = 1
      while i < args.length() {
        vals.push(self.eval(args[i]))
        i = i + 1
      }
      let text = format_values(
        fmt,
        vals,
        self.convfmt(),
        radix=self.locale.radix,
      )
      self.output_redirected(redir, text)
    }
    SIf(cond, then_s, else_s) =>
      if self.eval(cond).is_true(radix=self.locale.radix) {
        self.exec_stmt(then_s)
      } else if else_s is Some(alt) {
        self.exec_stmt(alt)
      }
    SWhile(cond, body) => {
      let mut running = true
      while running && self.eval(cond).is_true(radix=self.locale.radix) {
        self.exec_stmt(body) catch {
          BreakSignal => running = false
          ContinueSignal => ()
          e => raise e
        }
      }
    }
    SDoWhile(body, cond) => {
      let mut running = true
      while running {
        self.exec_stmt(body) catch {
          BreakSignal => running = false
          ContinueSignal => ()
          e => raise e
        }
        if running && !self.eval(cond).is_true(radix=self.locale.radix) {
          running = false
        }
      }
    }
    SFor(init, cond, step, body) => {
      if init is Some(e) {
        self.eval(e) |> ignore
      }
      let running = true
      while running {
        if cond is Some(c) {
          if !self.eval(c).is_true(radix=self.locale.radix) {
            break
          }
        }
        self.exec_stmt(body) catch {
          BreakSignal => break
          ContinueSignal => ()
          e => raise e
        }
        if step is Some(st) {
          self.eval(st) |> ignore
        }
      }
    }
    SForIn(var_name, arr_name, body) => {
      let m = self.array_ref(arr_name)
      let keys : Array[String] = []
      for k, _ in m {
        keys.push(k)
      }
      let mut i = 0
      while i < keys.length() {
        self.set_var(var_name, VStr(keys[i]))
        self.exec_stmt(body) catch {
          BreakSignal => break
          ContinueSignal => ()
          e => raise e
        }
        i = i + 1
      }
    }
    SBlock(stmts) => self.exec_block(stmts)
    SNext => raise NextSignal
    SNextFile => raise NextFileSignal
    SExit(code) => {
      let c = match code {
        Some(e) =>
          self.eval(e).to_num(radix=self.locale.radix).to_int64().to_int()
        None => 0
      }
      raise ExitSignal(c)
    }
    SReturn(value) => {
      let v = match value {
        Some(e) => self.eval(e)
        None => VUninit
      }
      raise ReturnSignal(v)
    }
    SBreak => raise BreakSignal
    SContinue => raise ContinueSignal
    SDelete(name, subs) =>
      match subs {
        None => clear_array(self.array_ref(name))
        Some(indices) => {
          let key = self.subscript_key(indices)
          let m = self.array_ref(name)
          m.remove(key) |> ignore
        }
      }
    SEmpty => ()
  }
}

///|
fn Interp::exec_block(
  self : Interp,
  stmts : Array[Stmt],
) -> Unit raise AwkError {
  let mut i = 0
  while i < stmts.length() {
    self.exec_stmt(stmts[i])
    i = i + 1
  }
}

///|
fn Interp::call(
  self : Interp,
  name : String,
  args : Array[Expr],
) -> Value raise AwkError {
  match self.prog.funcs.get(name) {
    Some(def) => self.call_function(def, args)
    None => self.call_builtin(name, args)
  }
}

///|
fn Interp::call_function(
  self : Interp,
  def : FuncDef,
  args : Array[Expr],
) -> Value raise AwkError {
  if self.frames.length() >= 1000 {
    raise AwkError("function call stack exhausted")
  }
  let frame : Frame = {
    scalars: Map([]),
    array_refs: Map([]),
    lazy_refs: Map([]),
    params: Map([]),
  }
  let mut i = 0
  while i < def.params.length() {
    frame.params.set(def.params[i], true)
    i = i + 1
  }
  i = 0
  while i < def.params.length() {
    let p = def.params[i]
    if i < args.length() {
      match args[i] {
        EVar(name) =>
          if self.prog.funcs.contains(name) {
            raise AwkError(
              "can't use function \{name} as argument in \{def.name}",
            )
          } else {
            let caller_lazy = match self.top_frame() {
              Some(f) =>
                if f.scalars.contains(name) || f.array_refs.contains(name) {
                  None
                } else {
                  f.lazy_refs.get(name)
                }
              None => None
            }
            match caller_lazy {
              Some(target) =>
                if self.arrays.contains(target) {
                  frame.array_refs.set(p, target)
                } else {
                  frame.lazy_refs.set(p, target)
                }
              None =>
                match self.known_array_name(name) {
                  Some(actual) => frame.array_refs.set(p, actual)
                  None =>
                    if self.has_scalar(name) {
                      frame.scalars.set(p, self.get_var(name))
                    } else {
                      match self.top_frame() {
                        Some(f) =>
                          if f.params.contains(name) {
                            let hidden = "\u{1F}loc\{self.local_seq}\u{1F}\{name}"
                            self.local_seq = self.local_seq + 1
                            let m : Map[String, Value] = Map([])
                            self.arrays.set(hidden, m)
                            f.array_refs.set(name, hidden)
                            frame.array_refs.set(p, hidden)
                          } else {
                            frame.lazy_refs.set(p, name)
                          }
                        None => frame.lazy_refs.set(p, name)
                      }
                    }
                }
            }
          }
        _ => frame.scalars.set(p, self.eval(args[i]))
      }
    }
    i = i + 1
  }
  self.frames.push(frame)
  let result = try {
    self.exec_block(def.body)
    VUninit
  } catch {
    ReturnSignal(v) => v
    e => {
      self.frames.pop() |> ignore
      raise e
    }
  }
  self.frames.pop() |> ignore
  result
}

///|
fn Interp::compile_regex(self : Interp, pat : String) -> Regex raise AwkError {
  match self.regex_cache.get(pat) {
    Some(r) => r
    None => {
      let r = Regex::compile_locale(pat, self.locale) catch {
        RegexError(msg) => raise AwkError("invalid regular expression: \{msg}")
      }
      self.regex_cache.set(pat, r)
      r
    }
  }
}

///|
fn Interp::regex_of(self : Interp, e : Expr) -> Regex raise AwkError {
  let pat = match e {
    ERegex(src) => src
    _ => self.eval(e).to_str(self.convfmt(), radix=self.locale.radix)
  }
  self.compile_regex(pat)
}

///|
fn Interp::exec_getline(
  self : Interp,
  src : GetlineSource,
  target : Expr?,
) -> Value raise AwkError {
  let rec = match src {
    GMain => self.getline_main()
    GFile(expr) => {
      let name = self.eval(expr).to_str(self.convfmt(), radix=self.locale.radix)
      let (ok, r) = self.getline_file(name)
      if !ok {
        return VNum(-1.0)
      }
      r
    }
    GPipe(expr) => {
      let cmd = self.eval(expr).to_str(self.convfmt(), radix=self.locale.radix)
      if cmd == "" {
        raise AwkError("null file name in print or getline")
      }
      if !self.pipe_streams.contains(cmd) {
        self.flush_redirect_buffers()
        let id = open_command_reader(cmd, locale=self.locale)
        let p : PipeState = { id, cmd, closed: false, status: 0, }
        self.pipe_streams.set(cmd, pipe_input_stream(p))
      }
      match self.pipe_streams.get(cmd) {
        Some(stream) => self.next_record(stream)
        None => None
      }
    }
  }
  match rec {
    None => VNum(0.0)
    Some(r) => {
      match target {
        None => self.set_record(r)
        Some(t) => {
          let lv = self.resolve_lvalue(t)
          self.lvalue_set(lv, v_input(r, radix=self.locale.radix))
        }
      }
      VNum(1.0)
    }
  }
}

///|
fn Interp::getline_main(self : Interp) -> String? raise AwkError {
  let mut done = false
  let mut result : String? = None
  while !done {
    if self.main_stream is None {
      if !self.open_next_source() {
        done = true
        continue
      }
    }
    let stream = match self.main_stream {
      Some(s) => s
      None => {
        done = true
        continue
      }
    }
    match self.next_record(stream) {
      Some(r) => {
        self.bump_counter("NR")
        self.bump_counter("FNR")
        result = Some(r)
        done = true
      }
      None => {
        close_stream_fd(stream)
        self.main_stream = None
      }
    }
  }
  result
}

///|
fn Interp::getline_file(
  self : Interp,
  file_name : String,
) -> (Bool, String?) raise AwkError {
  if file_name == "" {
    raise AwkError("null file name in print or getline")
  }
  if file_name == "-" || file_name == "/dev/stdin" {
    if !self.file_streams.contains(file_name) {
      self.file_streams.set(file_name, self.get_stdin_stream())
    }
    match self.file_streams.get(file_name) {
      Some(stream) => return (true, self.next_record(stream))
      None => return (true, None)
    }
  }
  if !self.file_streams.contains(file_name) {
    self.flush_redirect_buffers()
    let h = open_input_file(file_name)
    if h < 0 {
      return (false, None)
    }
    self.file_streams.set(file_name, file_input_stream(h, file_name))
  }
  match self.file_streams.get(file_name) {
    Some(stream) => {
      let rec = self.next_record(stream) catch {
        _ => {
          close_stream_fd(stream)
          stream.eof = true
          return (false, None)
        }
      }
      (true, rec)
    }
    None => (false, None)
  }
}

///|
fn Interp::bump_counter(self : Interp, name : String) -> Unit {
  let cur = match self.globals.get(name) {
    Some(v) => v.to_num(radix=self.locale.radix)
    None => 0.0
  }
  self.globals.set(name, VNum(cur + 1.0))
}

///|
fn Interp::next_record(
  self : Interp,
  stream : InputStream,
) -> String? raise AwkError {
  let rs = self.get_global_str("RS", "\n")
  match stream.source {
    MemSrc => self.next_record_of(stream.chars, stream, rs)
    _ => self.next_chunk_record(stream, rs)
  }
}

///|
fn compact_input_stream(stream : InputStream) -> Unit {
  let len = stream.chars.length()
  let off = stream.offset
  if off >= len {
    stream.chars = []
    stream.offset = 0
  } else if off >= 65536 && off * 2 >= len {
    let kept : Array[Char] = []
    let mut i = off
    while i < len {
      kept.push(stream.chars[i])
      i = i + 1
    }
    stream.chars = kept
    stream.offset = 0
  }
}

///|
/// Pulls one decoded chunk from a non-memory stream into `stream.chars`,
/// carrying incomplete multibyte sequences in `stream.pending` across reads.
fn pull_stream_chunk(
  stream : InputStream,
  locale : Locale,
) -> Unit raise AwkError {
  if stream.eof {
    return
  }
  let raw = match stream.source {
    MemSrc => {
      stream.eof = true
      return
    }
    StdinSrc => {
      let b = {
        errdefer {
          stream.eof = true
        }
        read_stdin_chunk()
      }
      b
    }
    FileSrc => {
      if stream.fd < 0 {
        stream.eof = true
        return
      }
      let fd = stream.fd
      let b = {
        errdefer {
          close_input_file(fd) |> ignore
          if stream.fd == fd {
            stream.fd = -1
          }
          stream.eof = true
        }
        read_input_chunk(fd, stream.label)
      }
      b
    }
    PipeSrc(p) => {
      let b = {
        errdefer p.finish_reader() |> ignore
        read_command_chunk(p.id, p.cmd)
      }
      b
    }
  }
  if raw.length() == 0 {
    if stream.pending.length() > 0 {
      let cs = locale.decode(Bytes::from_array(stream.pending)).to_array()
      stream.pending = []
      let mut i = 0
      while i < cs.length() {
        stream.chars.push(cs[i])
        i = i + 1
      }
    }
    stream.eof = true
    match stream.source {
      FileSrc => close_stream_fd(stream)
      PipeSrc(p) => p.finish_reader() |> ignore
      _ => ()
    }
    return
  }
  let combined : Array[Byte] = []
  let mut i = 0
  while i < stream.pending.length() {
    combined.push(stream.pending[i])
    i = i + 1
  }
  let mut j = 0
  while j < raw.length() {
    combined.push(raw[j])
    j = j + 1
  }
  let bytes = Bytes::from_array(combined)
  let safe = locale.complete_bytes(bytes)
  if safe > 0 {
    let prefix : Array[Byte] = []
    let mut k = 0
    while k < safe {
      prefix.push(bytes[k])
      k = k + 1
    }
    let cs = locale.decode(Bytes::from_array(prefix)).to_array()
    let mut i = 0
    while i < cs.length() {
      stream.chars.push(cs[i])
      i = i + 1
    }
  }
  let tail : Array[Byte] = []
  let mut t = safe
  while t < bytes.length() {
    tail.push(bytes[t])
    t = t + 1
  }
  stream.pending = tail
}

///|
fn Interp::next_chunk_record(
  self : Interp,
  stream : InputStream,
  rs : String,
) -> String? raise AwkError {
  let rs_chars = rs.to_array()
  if rs_chars.length() == 0 {
    self.next_stream_paragraph(stream)
  } else if rs_chars.length() == 1 {
    self.next_stream_single(stream, rs_chars[0])
  } else {
    // Regex record separators still need the whole stream to search with
    // absolute offsets; drain once, then split from memory.
    while !stream.eof {
      pull_stream_chunk(stream, self.locale)
    }
    let res = self.next_record_of(stream.chars, stream, rs)
    match res {
      None => {
        stream.chars = []
        stream.offset = 0
      }
      Some(_) => ()
    }
    res
  }
}

///|
fn Interp::next_stream_single(
  self : Interp,
  stream : InputStream,
  sep : Char,
) -> String? raise AwkError {
  let mut scan = stream.offset
  let mut result : String? = None
  let mut done = false
  while !done {
    let n = stream.chars.length()
    let mut i = scan
    let mut found = false
    while i < n {
      if stream.chars[i] == sep {
        found = true
        break
      }
      i = i + 1
    }
    if found {
      let rec = String::from_array(stream.chars[stream.offset:i])
      stream.offset = i + 1
      compact_input_stream(stream)
      result = Some(rec)
      done = true
    } else if stream.eof {
      if stream.offset < n {
        let rec = String::from_array(stream.chars[stream.offset:n])
        stream.offset = n
        compact_input_stream(stream)
        result = Some(rec)
      } else {
        compact_input_stream(stream)
        result = None
      }
      done = true
    } else {
      scan = i
      pull_stream_chunk(stream, self.locale)
    }
  }
  result
}

///|
fn Interp::next_stream_paragraph(
  self : Interp,
  stream : InputStream,
) -> String? raise AwkError {
  let mut start = stream.offset
  while true {
    let n = stream.chars.length()
    while start < n && stream.chars[start] == '\n' {
      start = start + 1
    }
    if start < n {
      break
    }
    if stream.eof {
      stream.offset = n
      compact_input_stream(stream)
      return None
    }
    pull_stream_chunk(stream, self.locale)
  }
  let mut scan = start
  let mut sep_end = -1
  while true {
    let n = stream.chars.length()
    let mut i = scan
    let mut found = false
    while i + 1 < n {
      if stream.chars[i] == '\n' && stream.chars[i + 1] == '\n' {
        found = true
        break
      }
      i = i + 1
    }
    if found {
      sep_end = i
      break
    }
    if stream.eof {
      break
    }
    scan = i
    pull_stream_chunk(stream, self.locale)
  }
  if sep_end >= 0 {
    let rec = String::from_array(stream.chars[start:sep_end])
    stream.offset = sep_end + 2
    compact_input_stream(stream)
    return Some(rec)
  }
  let n = stream.chars.length()
  let mut stop = n
  while stop > start && stream.chars[stop - 1] == '\n' {
    stop = stop - 1
  }
  let rec = String::from_array(stream.chars[start:stop])
  stream.offset = n
  compact_input_stream(stream)
  Some(rec)
}

///|
fn Interp::next_record_of(
  self : Interp,
  chars : Array[Char],
  stream : InputStream,
  rs : String,
) -> String? raise AwkError {
  let n = chars.length()
  if stream.offset >= n {
    return None
  }
  let rs_chars = rs.to_array()
  if rs_chars.length() == 0 {
    let mut start = stream.offset
    while start < n && chars[start] == '\n' {
      start = start + 1
    }
    if start >= n {
      stream.offset = n
      return None
    }
    let mut end = start
    let mut next = n
    let mut found_sep = false
    while end + 1 < n {
      if chars[end] == '\n' && chars[end + 1] == '\n' {
        next = end + 2
        while next < n && chars[next] == '\n' {
          next = next + 1
        }
        found_sep = true
        break
      }
      end = end + 1
    }
    if !found_sep {
      end = n
      while end > start && chars[end - 1] == '\n' {
        end = end - 1
      }
    }
    stream.offset = next
    Some(String::from_array(chars[start:end]))
  } else if rs_chars.length() == 1 {
    let sep = rs_chars[0]
    let mut i = stream.offset
    while i < n {
      if chars[i] == sep {
        let rec = String::from_array(chars[stream.offset:i])
        stream.offset = i + 1
        return Some(rec)
      }
      i = i + 1
    }
    let rec = String::from_array(chars[stream.offset:n])
    stream.offset = n
    Some(rec)
  } else {
    let re = match self.regex_cache.get(rs) {
      Some(r) => r
      None => {
        let r = Regex::compile_locale(rs, self.locale) catch {
          RegexError(msg) => raise AwkError("invalid RS: \{msg}")
        }
        self.regex_cache.set(rs, r)
        r
      }
    }
    let engine = re.engine_on(chars)
    // `^` anchors only at absolute offset 0, which reproduces onetrueawk's
    // initstat rules: it is live for the first record of a file (search
    // starts at 0) and dead afterwards, since every later record resumes
    // past a separator. Empty matches are ignored like fnematch's patlen 0.
    let mut from = stream.offset
    while from <= n {
      match re.find_in(engine, from) {
        Some((s, e)) =>
          if e > s {
            let rec = String::from_array(chars[stream.offset:s])
            stream.offset = e
            return Some(rec)
          } else {
            from = s + 1
          }
        None => break
      }
    }
    let rec = String::from_array(chars[stream.offset:n])
    stream.offset = n
    Some(rec)
  }
}

///|
fn Interp::open_next_source(self : Interp) -> Bool raise AwkError {
  let mut opened = false
  let mut done = false
  while !done {
    let argc = self
      .get_var("ARGC")
      .to_num(radix=self.locale.radix)
      .to_int64()
      .to_int()
    if self.arg_index < argc {
      let idx = self.arg_index
      self.arg_index = self.arg_index + 1
      let key = idx.to_string()
      let arg = match self.arrays.get("ARGV") {
        Some(m) =>
          match m.get(key) {
            Some(v) => v.to_str(self.convfmt(), radix=self.locale.radix)
            None => ""
          }
        None => ""
      }
      if arg == "" {
        continue
      }
      match parse_assignment(arg) {
        Some((name, value)) => {
          if value.contains("\n") {
            raise AwkError("newline in string")
          }
          self.set_var(
            name,
            v_input(
              decode_cmdline_escapes(value, self.locale),
              radix=self.locale.radix,
            ),
          )
          continue
        }
        None => {
          self.seen_file_operand = true
          self.globals.set("FILENAME", VStr(arg))
          if arg == "-" {
            self.stdin_used = true
            self.main_stream = Some(self.get_stdin_stream())
          } else {
            self.flush_redirect_buffers()
            let h = open_input_file(arg)
            if h < 0 {
              raise AwkError("can't open file '\{arg}'")
            }
            self.main_stream = Some(file_input_stream(h, arg))
          }
          self.globals.set("FNR", VNum(0.0))
          opened = true
          done = true
        }
      }
    } else if !self.stdin_used && !self.seen_file_operand {
      self.stdin_used = true
      self.main_stream = Some(self.get_stdin_stream())
      self.globals.set("FILENAME", VStr("-"))
      self.globals.set("FNR", VNum(0.0))
      opened = true
      done = true
    } else {
      done = true
    }
  }
  opened
}

///|
/// Decodes backslash escapes in command-line assignments, as POSIX awk
/// does for both -v and `name=value` operands.
fn decode_cmdline_escapes(s : String, locale : Locale) -> String {
  let cs = s.to_array()
  let n = cs.length()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < n {
    let c = cs[i]
    if c != '\\' || i + 1 >= n {
      locale_push_char_bytes(bs, locale, c.to_int())
      i = i + 1
      continue
    }
    let e = cs[i + 1]
    if e >= '0' && e <= '9' {
      let mut value = 0
      let mut digits = 0
      while digits < 3 && i + 1 + digits < n {
        let d = cs[i + 1 + digits]
        if d < '0' || d > '9' {
          break
        }
        value = value * 8 + (d.to_int() - 48)
        digits = digits + 1
      }
      bs.push((value & 255).to_byte())
      i = i + 1 + digits
    } else {
      let decoded = match e {
        'n' => '\n'
        't' => '\t'
        'r' => '\r'
        'a' => '\u{07}'
        'b' => '\u{08}'
        'f' => '\u{0C}'
        'v' => '\u{0B}'
        '\\' => '\\'
        _ => e
      }
      locale_push_char_bytes(bs, locale, decoded.to_int())
      i = i + 2
    }
  }
  locale.decode(Bytes::from_array(bs))
}

///|
fn parse_assignment(arg : String) -> (String, String)? {
  let cs = arg.to_array()
  let n = cs.length()
  if n == 0 {
    return None
  }
  let first = cs[0]
  let ok_first = (first >= 'a' && first <= 'z') ||
    (first >= 'A' && first <= 'Z') ||
    first == '_'
  if !ok_first {
    return None
  }
  let mut i = 1
  while i < n {
    let c = cs[i]
    if c == '=' {
      if i == n {
        return None
      }
      return Some(
        (String::from_array(cs[0:i]), String::from_array(cs[i + 1:n])),
      )
    }
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '_'
    if !ok {
      return None
    }
    i = i + 1
  }
  None
}

///|
fn Interp::flush_stdout(self : Interp) -> Unit raise AwkError {
  self.out_pending = 0
  if !self.out_buf.is_empty() {
    let text = self.out_buf.to_string()
    self.out_buf.reset()
    if !write_stdout_text(text, locale=self.locale) {
      raise AwkError("write error on stdout")
    }
  }
}

///|
/// Buffers standard output; the CLI streams it in bounded chunks on native
/// and Node js targets while library runs collect every byte for `output()`.
fn Interp::write_stdout_buffer(
  self : Interp,
  text : String,
) -> Unit raise AwkError {
  self.out_buf.write_string(text)
  self.out_pending = self.out_pending + text.length()
  if self.stream_stdout && self.out_pending >= 65536 {
    self.flush_stdout()
  }
}

///|
fn Interp::output_redirected(
  self : Interp,
  redir : Redirect?,
  text : String,
) -> Unit raise AwkError {
  match redir {
    None => self.write_stdout_buffer(text)
    Some(RFile(expr)) => {
      let name = self.eval(expr).to_str(self.convfmt(), radix=self.locale.radix)
      self.write_named_target(name, text, false)
    }
    Some(RAppend(expr)) => {
      let name = self.eval(expr).to_str(self.convfmt(), radix=self.locale.radix)
      self.write_named_target(name, text, true)
    }
    Some(RPipe(expr)) => {
      let name = self.eval(expr).to_str(self.convfmt(), radix=self.locale.radix)
      self.write_pipe_target(name, text)
    }
  }
}

///|
/// Output to `name`: /dev/stdout and /dev/stderr are the process streams,
/// any other name is a regular file kept open until close() or exit.
fn Interp::write_named_target(
  self : Interp,
  name : String,
  text : String,
  append : Bool,
) -> Unit raise AwkError {
  if name == "" {
    raise AwkError("null file name in print or getline")
  }
  if name == "/dev/stdout" {
    self.write_stdout_buffer(text)
    return
  }
  if name == "/dev/stderr" {
    if !write_stderr_text(text, locale=self.locale) {
      raise AwkError("write error on /dev/stderr")
    }
    return
  }
  self.write_file_target(name, text, append)
}

///|
/// Redirections keep the first-open mode until close(). On native, js and
/// wasm targets a buffered file handle is flushed at 64K characters and at
/// every point where the file must be visible to a command, getline,
/// fflush() or close(); wasm-gc batches in memory and writes the whole
/// content at those sync points.
fn Interp::write_file_target(
  self : Interp,
  name : String,
  text : String,
  append : Bool,
) -> Unit raise AwkError {
  match self.redirs.get(name) {
    Some(buf) => {
      buf.content.write_string(text)
      buf.pending = buf.pending + text.length()
      self.maybe_flush_redirect(name, buf)
    }
    None => {
      self.flush_stdout()
      let handle = if redirect_handles_supported() {
        let h = redirect_open(name, append)
        Some(h)
      } else {
        None
      }
      let buf : RedirectBuf = {
        content: StringBuilder(),
        append,
        written: 0,
        pending: 0,
        synced: false,
        handle,
      }
      buf.content.write_string(text)
      buf.pending = buf.pending + text.length()
      self.redirs.set(name, buf)
      self.maybe_flush_redirect(name, buf)
    }
  }
}

///|
fn Interp::maybe_flush_redirect(
  self : Interp,
  name : String,
  buf : RedirectBuf,
) -> Unit raise AwkError {
  match buf.handle {
    Some(_) =>
      if buf.pending >= 65536 {
        flush_redirect(name, buf, self.locale)
      }
    None => ()
  }
}

///|
fn Interp::write_pipe_target(
  self : Interp,
  name : String,
  text : String,
) -> Unit raise AwkError {
  if name == "" {
    raise AwkError("null file name in print or getline")
  }
  let id = match self.pipe_writers.get(name) {
    Some(id) => id
    None => {
      self.flush_stdout()
      self.flush_redirect_buffers()
      let id = open_command_writer(name, locale=self.locale)
      self.pipe_writers.set(name, id)
      id
    }
  }
  if !write_command_writer(id, text, locale=self.locale) {
    raise AwkError("write error on \{name}")
  }
}

///|
fn flush_redirect(
  name : String,
  buf : RedirectBuf,
  locale : Locale,
) -> Unit raise AwkError {
  let handle = match buf.handle {
    Some(h) => h
    None => return
  }
  if buf.pending <= 0 {
    return
  }
  let text = buf.content.to_string()
  buf.content.reset()
  buf.pending = 0
  if !redirect_write(handle, locale.encode(text)) {
    raise AwkError("can't write file '\{name}'")
  }
  buf.synced = true
}

///|
fn flush_redirect_target(
  name : String,
  buf : RedirectBuf,
  locale : Locale,
) -> Unit raise AwkError {
  match buf.handle {
    Some(_) => flush_redirect(name, buf, locale)
    None => sync_redirect(name, buf, locale)
  }
}

///|
fn close_redirect_entry(
  name : String,
  buf : RedirectBuf,
  locale : Locale,
) -> Unit raise AwkError {
  let mut msg : String? = None
  flush_redirect_target(name, buf, locale) catch {
    AwkError(m) => msg = Some(m)
    _ => msg = Some("can't write file '\{name}'")
  }
  match buf.handle {
    Some(h) => redirect_close(h)
    None => ()
  }
  match msg {
    Some(m) => raise AwkError(m)
    None => ()
  }
}

///|
/// Flushes buffered redirect files before a command, getline or system() may
/// read them.
fn Interp::flush_redirect_buffers(self : Interp) -> Unit raise AwkError {
  self.flush_files()
}

///|
fn sync_redirect(
  name : String,
  buf : RedirectBuf,
  locale : Locale,
) -> Unit raise AwkError {
  if buf.pending <= 0 && buf.synced {
    return
  }
  let all = buf.content.to_string()
  let total = all.to_array().length()
  try {
    if buf.append {
      if buf.written >= total {
        buf.pending = 0
        buf.synced = true
        return
      }
      let tail = String::from_array(all.to_array()[buf.written:total])
      let existing = if @fs.path_exists(name) {
        locale.decode(@fs.read_file_to_bytes(name))
      } else {
        ""
      }
      @fs.write_bytes_to_file(name, locale.encode(existing + tail))
    } else {
      @fs.write_bytes_to_file(name, locale.encode(all))
    }
  } catch {
    @fs.IOError(msg) => raise AwkError("can't write file '\{name}': \{msg}")
  }
  buf.written = total
  buf.pending = 0
  buf.synced = true
}

///|
/// fflush(name): flushes an open target; input streams and write pipes are
/// already unbuffered on this side, so those only report whether open.
fn Interp::flush_target(self : Interp, name : String) -> Bool {
  if name == "/dev/stdout" {
    self.flush_stdout() catch {
      _ => return false
    }
    return true
  }
  if name == "/dev/stderr" {
    return true
  }
  if self.redirs.contains(name) ||
    self.pipe_writers.contains(name) ||
    self.file_streams.contains(name) ||
    self.pipe_streams.contains(name) {
    match self.redirs.get(name) {
      Some(buf) =>
        flush_redirect_target(name, buf, self.locale) catch {
          _ => return false
        }
      None => ()
    }
    return true
  }
  false
}

///|
fn Interp::flush_files(self : Interp) -> Unit raise AwkError {
  let names : Array[String] = []
  for k, _ in self.redirs {
    names.push(k)
  }
  let mut i = 0
  while i < names.length() {
    match self.redirs.get(names[i]) {
      Some(buf) => flush_redirect_target(names[i], buf, self.locale)
      None => ()
    }
    i = i + 1
  }
}

///|
/// fflush() / fflush(""): flushes stdout and every open output.
fn Interp::flush_all(self : Interp) -> Unit raise AwkError {
  self.flush_stdout()
  self.flush_files()
}

///|
/// End of program: waits for every `print | cmd` command to finish.
fn Interp::close_pipes(self : Interp) -> Unit {
  let cmds : Array[String] = []
  for k, _ in self.pipe_writers {
    cmds.push(k)
  }
  let mut i = 0
  while i < cmds.length() {
    let cmd = cmds[i]
    let rc = match self.pipe_writers.get(cmd) {
      Some(id) => close_command_writer(id)
      None => 0
    }
    self.pipe_writers.remove(cmd) |> ignore
    if rc == -1 {
      eprintln("moonawk: warning: i/o error occurred while closing \{cmd}")
    }
    i = i + 1
  }
}

///|
/// End of program: flushes and closes every redirected output file.
fn Interp::close_redirects(self : Interp) -> Unit raise AwkError {
  let names : Array[String] = []
  for k, _ in self.redirs {
    names.push(k)
  }
  let mut first : String? = None
  let mut i = 0
  while i < names.length() {
    let name = names[i]
    match self.redirs.get(name) {
      Some(buf) =>
        close_redirect_entry(name, buf, self.locale) catch {
          AwkError(m) =>
            match first {
              None => first = Some(m)
              Some(_) => ()
            }
          _ => ()
        }
      None => ()
    }
    self.redirs.remove(name) |> ignore
    i = i + 1
  }
  match first {
    Some(m) => raise AwkError(m)
    None => ()
  }
}

///|
/// End of program: waits for every open `cmd | getline` command to finish.
fn Interp::close_pipe_readers(self : Interp) -> Unit {
  let cmds : Array[String] = []
  for k, _ in self.pipe_streams {
    cmds.push(k)
  }
  let mut i = 0
  while i < cmds.length() {
    let cmd = cmds[i]
    match self.pipe_streams.get(cmd) {
      Some(stream) =>
        match stream.source {
          PipeSrc(p) => p.finish_reader() |> ignore
          _ => ()
        }
      None => ()
    }
    self.pipe_streams.remove(cmd) |> ignore
    i = i + 1
  }
}

///|
/// Closes any still-open file descriptors for `getline < file` streams and
/// the current main-input file; standard input's fd 0 is left open.
fn Interp::close_input_streams(self : Interp) -> Unit {
  for _, stream in self.file_streams {
    close_stream_fd(stream)
  }
  match self.main_stream {
    Some(stream) => close_stream_fd(stream)
    None => ()
  }
}

///|
fn Interp::close_target(self : Interp, name : String) -> Int32 raise AwkError {
  let mut known = false
  let mut failed = false
  if self.redirs.contains(name) {
    match self.redirs.get(name) {
      Some(buf) => close_redirect_entry(name, buf, self.locale)
      None => ()
    }
    self.redirs.remove(name) |> ignore
    known = true
  }
  if self.file_streams.contains(name) {
    match self.file_streams.get(name) {
      Some(stream) => close_stream_fd(stream)
      None => ()
    }
    self.file_streams.remove(name) |> ignore
    known = true
  }
  if self.pipe_writers.contains(name) {
    let id = match self.pipe_writers.get(name) {
      Some(id) => id
      None => -1
    }
    self.pipe_writers.remove(name) |> ignore
    if close_command_writer(id) == -1 {
      failed = true
    }
    known = true
  }
  if self.pipe_streams.contains(name) {
    match self.pipe_streams.get(name) {
      Some(stream) =>
        match stream.source {
          PipeSrc(p) => if p.finish_reader() == -1 { failed = true }
          _ => ()
        }
      None => ()
    }
    self.pipe_streams.remove(name) |> ignore
    known = true
  }
  if name == "/dev/stdout" || name == "/dev/stderr" || name == "/dev/stdin" {
    known = true
  }
  if failed || !known {
    -1
  } else {
    0
  }
}

///|
fn Interp::run_rules(self : Interp) -> Unit raise AwkError {
  let mut ri = 0
  while ri < self.prog.rules.length() {
    let rule = self.prog.rules[ri]
    let mut matched = false
    match rule.pattern {
      PAlways => matched = true
      PExpr(expr) => matched = self.eval(expr).is_true(radix=self.locale.radix)
      PRange(start, stop) => {
        if self.range_active[ri] {
          matched = true
        } else if self.eval(start).is_true(radix=self.locale.radix) {
          self.range_active[ri] = true
          matched = true
        }
        if matched && self.eval(stop).is_true(radix=self.locale.radix) {
          self.range_active[ri] = false
        } else if matched {
          self.range_active[ri] = true
        }
      }
    }
    if matched {
      match rule.action {
        None => {
          self.ensure_record()
          let ors = self.get_global_str("ORS", "\n")
          self.write_stdout_buffer(self.record)
          self.write_stdout_buffer(ors)
        }
        Some(stmts) => self.exec_block(stmts)
      }
    }
    ri = ri + 1
  }
}

///|
fn Interp::main_loop(self : Interp) -> Unit raise AwkError {
  let mut stop = false
  while !stop {
    if self.main_stream is None {
      if !self.open_next_source() {
        break
      }
    }
    let stream = match self.main_stream {
      Some(s) => s
      None => break
    }
    match self.next_record(stream) {
      None => {
        close_stream_fd(stream)
        self.main_stream = None
      }
      Some(rec) => {
        self.set_record(rec)
        self.bump_counter("NR")
        self.bump_counter("FNR")
        self.run_rules() catch {
          NextSignal => ()
          NextFileSignal => {
            close_stream_fd(stream)
            self.main_stream = None
          }
          ExitSignal(code) => {
            self.exit_code = code
            close_stream_fd(stream)
            self.main_stream = None
            stop = true
          }
          e => raise e
        }
      }
    }
  }
}

///|
fn Interp::run_body(self : Interp) -> Unit raise AwkError {
  let mut begin_exit = false
  try {
    for block in self.prog.begin {
      self.exec_block(block)
    }
  } catch {
    ExitSignal(code) => {
      self.exit_code = code
      begin_exit = true
    }
    NextSignal | NextFileSignal | BreakSignal | ContinueSignal =>
      raise AwkError("illegal break, continue, next or nextfile from BEGIN")
    ReturnSignal(_) => raise AwkError("return not in function")
    e => raise e
  }
  if !begin_exit &&
    (self.prog.rules.length() > 0 || self.prog.end_blocks.length() > 0) {
    self.main_loop() catch {
      BreakSignal => raise AwkError("break illegal outside of loop")
      ContinueSignal => raise AwkError("continue illegal outside of loop")
      ReturnSignal(_) => raise AwkError("return not in function")
      e => raise e
    }
  }
  try {
    for block in self.prog.end_blocks {
      self.exec_block(block)
    }
  } catch {
    ExitSignal(code) => self.exit_code = code
    NextSignal | NextFileSignal | BreakSignal | ContinueSignal =>
      raise AwkError("illegal break, continue, next or nextfile from END")
    ReturnSignal(_) => raise AwkError("return not in function")
    e => raise e
  }
}

///|
pub fn Interp::run(self : Interp) -> Unit raise AwkError {
  errdefer {
    self.close_pipes()
    self.close_pipe_readers()
    self.close_input_streams()
    self.close_redirects() catch {
      _ => ()
    }
    if self.stream_stdout {
      self.flush_stdout() catch {
        _ => ()
      }
    }
  }
  self.run_body()
  self.close_pipes()
  self.close_pipe_readers()
  self.close_input_streams()
  self.close_redirects()
  if self.stream_stdout {
    self.flush_stdout()
  }
}

///|
/// Convenience entry point for embedding: runs `program_text` over `input`
/// and returns what the program printed to standard output. Locale categories
/// come from the process environment; pass an explicit `Locale` with
/// `interpret_with_locale` for reproducible locale behavior.
///
/// # Example
/// ```mbt check
/// test {
///   let input = "moonbitlang/x 0.5.10 runtime\n" +
///     "moonbitlang/core 0.6.0 runtime\n" +
///     "tooling/cli 1.2.0 dev\n"
///   let out = @moonawk.interpret("$3 == \"dev\" { print $1 }", input)
///   assert_eq(out, "tooling/cli\n")
/// }
/// ```
pub fn interpret(
  program_text : String,
  input : String,
) -> String raise AwkError {
  interpret_with_locale(program_text, input, Locale::from_env())
}

///|
/// Like `interpret`, under an explicit locale profile instead of reading
/// locale variables from the process environment.
///
/// # Example
/// ```mbt check
/// test {
///   let env : Map[String, String] = Map([("LC_NUMERIC", "de_DE.UTF-8")])
///   let locale = @moonawk.Locale::resolve(env)
///   let out = @moonawk.interpret_with_locale(
///     "BEGIN { printf \"%.1f\\n\", 2.5 }", "", locale,
///   )
///   assert_eq(out, "2,5\n")
/// }
/// ```
pub fn interpret_with_locale(
  program_text : String,
  input : String,
  locale : Locale,
) -> String raise AwkError {
  let prog = parse_program_locale(program_text, locale) catch {
    ParseError(msg) => raise AwkError(msg)
  }
  let it = Interp::new(prog, [], locale~)
  it.set_stdin(input)
  it.run()
  it.output()
}
