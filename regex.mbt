///|
/// POSIX ERE engine.
///
/// The engine parses a pattern into a tree and answers "which positions can
/// this node end at, starting here" with memoization. Leftmost-longest
/// matching then falls out of taking the leftmost start and the largest end.
pub(all) suberror RegexError {
  RegexError(String)
}

///|
priv enum ClassItem {
  ClassChar(Char)
  ClassRange(Char, Char)
  ClassNamed(String)
}

///|
priv enum NodeKind {
  NChar(Char)
  NAny
  NStart
  NEnd
  NClass(Bool, Array[ClassItem])
  NConcat(Array[RegexNode])
  NAlt(Array[RegexNode])
  /// Repeat child between min and max times; max -1 means unbounded.
  NRepeat(RegexNode, Int32, Int32)
  NEmpty
}

///|
priv struct RegexNode {
  uid : Int32
  kind : NodeKind
}

///|
pub struct Regex {
  priv root : RegexNode
}

///|
priv struct RegexParser {
  chars : Array[Char]
  mut pos : Int32
  mut uid : Int32
}

///|
fn RegexParser::peek(self : RegexParser) -> Char? {
  if self.pos < self.chars.length() {
    Some(self.chars[self.pos])
  } else {
    None
  }
}

///|
fn RegexParser::peek_at(self : RegexParser, offset : Int32) -> Char? {
  let i = self.pos + offset
  if i < self.chars.length() {
    Some(self.chars[i])
  } else {
    None
  }
}

///|
fn RegexParser::mk(self : RegexParser, kind : NodeKind) -> RegexNode {
  let u = self.uid
  self.uid = self.uid + 1
  { uid: u, kind, }
}

///|
fn RegexParser::parse_alt(self : RegexParser) -> RegexNode raise RegexError {
  let branches : Array[RegexNode] = [self.parse_concat()]
  while self.peek() == Some('|') {
    self.pos = self.pos + 1
    branches.push(self.parse_concat())
  }
  if branches.length() == 1 {
    branches[0]
  } else {
    self.mk(NAlt(branches))
  }
}

///|
fn RegexParser::parse_concat(self : RegexParser) -> RegexNode raise RegexError {
  let items : Array[RegexNode] = []
  let mut scanning = true
  while scanning {
    match self.peek() {
      None | Some('|') | Some(')') => scanning = false
      _ => items.push(self.parse_repeat())
    }
  }
  if items.length() == 0 {
    self.mk(NEmpty)
  } else if items.length() == 1 {
    items[0]
  } else {
    self.mk(NConcat(items))
  }
}

///|
fn RegexParser::parse_repeat(self : RegexParser) -> RegexNode raise RegexError {
  let mut node = self.parse_atom()
  let mut scanning = true
  while scanning {
    match self.peek() {
      Some('*') => {
        self.pos = self.pos + 1
        node = self.mk(NRepeat(node, 0, -1))
      }
      Some('+') => {
        self.pos = self.pos + 1
        node = self.mk(NRepeat(node, 1, -1))
      }
      Some('?') => {
        self.pos = self.pos + 1
        node = self.mk(NRepeat(node, 0, 1))
      }
      Some('{') =>
        match self.try_interval() {
          Some((min, max)) => node = self.mk(NRepeat(node, min, max))
          None => scanning = false
        }
      _ => scanning = false
    }
  }
  node
}

///|
fn RegexParser::try_interval(self : RegexParser) -> (Int32, Int32)? {
  let save = self.pos
  self.pos = self.pos + 1
  let mut min = 0
  let mut digits = 0
  while self.peek() is Some(c) && c >= '0' && c <= '9' {
    min = min * 10 + (c.to_int() - 48)
    digits = digits + 1
    self.pos = self.pos + 1
  }
  if digits == 0 {
    self.pos = save
    return None
  }
  if self.peek() == Some('}') {
    self.pos = self.pos + 1
    return Some((min, min))
  }
  if self.peek() != Some(',') {
    self.pos = save
    return None
  }
  self.pos = self.pos + 1
  let mut max = 0
  let mut max_digits = 0
  while self.peek() is Some(c) && c >= '0' && c <= '9' {
    max = max * 10 + (c.to_int() - 48)
    max_digits = max_digits + 1
    self.pos = self.pos + 1
  }
  if self.peek() != Some('}') {
    self.pos = save
    return None
  }
  self.pos = self.pos + 1
  if max_digits == 0 {
    Some((min, -1))
  } else if max < min {
    Some((min, min))
  } else {
    Some((min, max))
  }
}

///|
fn RegexParser::parse_atom(self : RegexParser) -> RegexNode raise RegexError {
  match self.peek() {
    None => self.mk(NEmpty)
    Some('(') => {
      self.pos = self.pos + 1
      let inner = self.parse_alt()
      if self.peek() != Some(')') {
        raise RegexError("unbalanced '('")
      }
      self.pos = self.pos + 1
      inner
    }
    Some('[') => self.parse_bracket()
    Some('.') => {
      self.pos = self.pos + 1
      self.mk(NAny)
    }
    Some('^') => {
      self.pos = self.pos + 1
      self.mk(NStart)
    }
    Some('$') => {
      self.pos = self.pos + 1
      self.mk(NEnd)
    }
    Some('\\') => {
      self.pos = self.pos + 1
      let c = match self.peek() {
        Some(ch) => ch
        None => raise RegexError("trailing backslash")
      }
      self.pos = self.pos + 1
      self.mk(NChar(decode_escape(c)))
    }
    Some(c) => {
      self.pos = self.pos + 1
      self.mk(NChar(c))
    }
  }
}

///|
fn decode_escape(c : Char) -> Char {
  match c {
    'n' => '\n'
    't' => '\t'
    'r' => '\r'
    'f' => '\u{0C}'
    'v' => '\u{0B}'
    'a' => '\u{07}'
    'b' => '\u{08}'
    _ => c
  }
}

///|
fn RegexParser::parse_class_char(self : RegexParser) -> Char raise RegexError {
  let c = match self.peek() {
    Some(ch) => ch
    None => raise RegexError("unterminated bracket expression")
  }
  if c == '\\' {
    self.pos = self.pos + 1
    let escaped = match self.peek() {
      Some(ch) => ch
      None => raise RegexError("unterminated bracket expression")
    }
    self.pos = self.pos + 1
    decode_escape(escaped)
  } else {
    self.pos = self.pos + 1
    c
  }
}

///|
fn RegexParser::parse_bracket(self : RegexParser) -> RegexNode raise RegexError {
  self.pos = self.pos + 1
  let mut negated = false
  if self.peek() == Some('^') {
    negated = true
    self.pos = self.pos + 1
  }
  let items : Array[ClassItem] = []
  let mut first = true
  let mut closed = false
  while !closed {
    let c = match self.peek() {
      Some(ch) => ch
      None => raise RegexError("unterminated bracket expression")
    }
    if c == ']' && !first {
      self.pos = self.pos + 1
      closed = true
      continue
    }
    first = false
    if c == '[' && self.peek_at(1) == Some(':') {
      let mut j = self.pos + 2
      let mut found = false
      while j + 1 < self.chars.length() {
        if self.chars[j] == ':' && self.chars[j + 1] == ']' {
          found = true
          break
        }
        j = j + 1
      }
      if found {
        let name = String::from_array(self.chars[self.pos + 2:j])
        items.push(ClassNamed(name))
        self.pos = j + 2
        continue
      }
    }
    let lo = self.parse_class_char()
    if self.peek() == Some('-') && self.peek_at(1) is Some(n) && n != ']' {
      self.pos = self.pos + 1
      let hi = self.parse_class_char()
      items.push(ClassRange(lo, hi))
    } else {
      items.push(ClassChar(lo))
    }
  }
  if items.length() == 0 {
    raise RegexError("empty bracket expression")
  }
  self.mk(NClass(negated, items))
}

///|
pub fn Regex::compile(source : String) -> Regex raise RegexError {
  let parser = { chars: source.to_array(), pos: 0, uid: 0, }
  let root = parser.parse_alt()
  if parser.pos < parser.chars.length() {
    raise RegexError("unbalanced ')'")
  }
  { root, }
}

///|
fn class_named_matches(name : String, c : Char) -> Bool {
  match name {
    "alpha" => (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
    "digit" => c >= '0' && c <= '9'
    "alnum" =>
      (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
    "upper" => c >= 'A' && c <= 'Z'
    "lower" => c >= 'a' && c <= 'z'
    "space" =>
      c == ' ' ||
      c == '\t' ||
      c == '\n' ||
      c == '\r' ||
      c == '\u{B}' ||
      c == '\u{C}'
    "blank" => c == ' ' || c == '\t'
    "cntrl" => c.to_int() < 32 || c.to_int() == 127
    "print" => c.to_int() >= 32 && c.to_int() < 127
    "graph" => c.to_int() > 32 && c.to_int() < 127
    "punct" =>
      c.to_int() > 32 &&
      c.to_int() < 127 &&
      !((c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9'))
    "xdigit" =>
      (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')
    _ => false
  }
}

///|
fn class_matches(items : Array[ClassItem], c : Char) -> Bool {
  let mut i = 0
  while i < items.length() {
    let matched = match items[i] {
      ClassChar(x) => x == c
      ClassRange(lo, hi) => c >= lo && c <= hi
      ClassNamed(name) => class_named_matches(name, c)
    }
    if matched {
      return true
    }
    i = i + 1
  }
  false
}

///|
fn dedupe_positions(xs : Array[Int32]) -> Array[Int32] {
  let seen : Map[Int32, Bool] = Map([])
  let out : Array[Int32] = []
  let mut i = 0
  while i < xs.length() {
    let x = xs[i]
    if !seen.contains(x) {
      seen.set(x, true)
      out.push(x)
    }
    i = i + 1
  }
  out
}

///|
priv struct Engine {
  text : Array[Char]
  memo : Map[Int64, Array[Int32]]
}

///|
fn Engine::new(text : String) -> Engine {
  { text: text.to_array(), memo: Map([]), }
}

///|
fn Engine::memo_key(uid : Int32, pos : Int32) -> Int64 {
  uid.to_int64() * 4294967296L + pos.to_int64()
}

///|
fn Engine::ends(self : Engine, node : RegexNode, pos : Int32) -> Array[Int32] {
  let key = Engine::memo_key(node.uid, pos)
  match self.memo.get(key) {
    Some(r) => r
    None => {
      let r = self.compute(node, pos)
      self.memo.set(key, r)
      r
    }
  }
}

///|
fn Engine::step(
  self : Engine,
  positions : Array[Int32],
  child : RegexNode,
) -> Array[Int32] {
  let out : Array[Int32] = []
  let mut i = 0
  while i < positions.length() {
    let ends = self.ends(child, positions[i])
    let mut j = 0
    while j < ends.length() {
      out.push(ends[j])
      j = j + 1
    }
    i = i + 1
  }
  dedupe_positions(out)
}

///|
fn Engine::repeat_ends(
  self : Engine,
  child : RegexNode,
  min : Int32,
  max : Int32,
  pos : Int32,
) -> Array[Int32] {
  let mut frontier : Array[Int32] = [pos]
  let mut k = 0
  while k < min && frontier.length() > 0 {
    frontier = self.step(frontier, child)
    k = k + 1
  }
  if frontier.length() == 0 {
    return []
  }
  let seen : Map[Int32, Bool] = Map([])
  let out : Array[Int32] = []
  let mut i = 0
  while i < frontier.length() {
    let p = frontier[i]
    if !seen.contains(p) {
      seen.set(p, true)
      out.push(p)
    }
    i = i + 1
  }
  let mut current = frontier
  let mut rounds = min
  let mut running = true
  while running && (max < 0 || rounds < max) {
    let next = self.step(current, child)
    let fresh : Array[Int32] = []
    let mut j = 0
    while j < next.length() {
      let p = next[j]
      if !seen.contains(p) {
        seen.set(p, true)
        fresh.push(p)
        out.push(p)
      }
      j = j + 1
    }
    rounds = rounds + 1
    if next.length() == 0 {
      running = false
    } else if fresh.length() == 0 && max < 0 {
      running = false
    } else {
      current = next
    }
  }
  out
}

///|
fn Engine::compute(
  self : Engine,
  node : RegexNode,
  pos : Int32,
) -> Array[Int32] {
  let len = self.text.length()
  match node.kind {
    NChar(c) => if pos < len && self.text[pos] == c { [pos + 1] } else { [] }
    NAny => if pos < len { [pos + 1] } else { [] }
    NStart => if pos == 0 { [pos] } else { [] }
    NEnd => if pos == len { [pos] } else { [] }
    NEmpty => [pos]
    NClass(negated, items) =>
      if pos < len && class_matches(items, self.text[pos]) != negated {
        [pos + 1]
      } else {
        []
      }
    NAlt(branches) => {
      let out : Array[Int32] = []
      let mut i = 0
      while i < branches.length() {
        let ends = self.ends(branches[i], pos)
        let mut j = 0
        while j < ends.length() {
          out.push(ends[j])
          j = j + 1
        }
        i = i + 1
      }
      dedupe_positions(out)
    }
    NConcat(items) => {
      let mut current : Array[Int32] = [pos]
      let mut i = 0
      while i < items.length() && current.length() > 0 {
        current = self.step(current, items[i])
        i = i + 1
      }
      current
    }
    NRepeat(child, min, max) => self.repeat_ends(child, min, max, pos)
  }
}

///|
/// Leftmost-longest search: earliest start with any match, longest end at
/// that start. Returns zero-based half-open character offsets.
pub fn Regex::find_from(
  self : Regex,
  text : String,
  from : Int32,
) -> (Int32, Int32)? {
  let engine = Engine::new(text)
  let len = engine.text.length()
  let mut start = if from < 0 { 0 } else { from }
  while start <= len {
    let ends = engine.ends(self.root, start)
    if ends.length() > 0 {
      let mut best = ends[0]
      let mut i = 1
      while i < ends.length() {
        if ends[i] > best {
          best = ends[i]
        }
        i = i + 1
      }
      return Some((start, best))
    }
    start = start + 1
  }
  None
}

///|
pub fn Regex::find(self : Regex, text : String) -> (Int32, Int32)? {
  self.find_from(text, 0)
}

///|
pub fn Regex::matches(self : Regex, text : String) -> Bool {
  self.find(text) is Some(_)
}
