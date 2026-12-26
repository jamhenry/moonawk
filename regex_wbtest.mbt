///|
fn rfind(pat : String, text : String) -> String {
  try {
    let re = Regex::compile(pat)
    match re.find(text) {
      Some((s, e)) => "\{s},\{e}"
      None => "none"
    }
  } catch {
    RegexError(_) => "ERR"
  }
}

///|
fn rfind_from(pat : String, text : String, from : Int32) -> String {
  try {
    let re = Regex::compile(pat)
    match re.find_from(text, from) {
      Some((s, e)) => "\{s},\{e}"
      None => "none"
    }
  } catch {
    RegexError(_) => "ERR"
  }
}

///|
test "literal and leftmost-longest" {
  inspect(rfind("abc", "xabcx"), content="1,4")
  inspect(rfind("a|ab", "ab"), content="0,2")
  inspect(rfind("ab|a", "ab"), content="0,2")
  inspect(rfind("a*", "baaa"), content="0,0")
  inspect(rfind_from("a*", "baaa", 1), content="1,4")
  inspect(rfind("x", "abc"), content="none")
  inspect(rfind("", "abc"), content="0,0")
}

///|
test "anchors and dot" {
  inspect(rfind("^abc$", "abc"), content="0,3")
  inspect(rfind("^abc$", "xabc"), content="none")
  inspect(rfind("^a.c$", "axc"), content="0,3")
  inspect(rfind("a.c", "a\nc"), content="0,3")
}

///|
test "bracket expressions" {
  inspect(rfind("[a-c]+", "xxabc"), content="2,5")
  inspect(rfind("[^a-c]+", "abXYZc"), content="2,5")
  inspect(rfind("[]a]+", "x]a"), content="1,3")
  inspect(rfind("[[:digit:]]+", "ab123"), content="2,5")
  inspect(rfind("[[:alpha:][:digit:]_]+", "!!ab_1!!"), content="2,6")
  inspect(rfind("[a-]+", "x-a"), content="1,3")
}

///|
test "quantifiers" {
  inspect(rfind("ab{2,3}c", "xabbc"), content="1,5")
  inspect(rfind("ab{2,3}c", "abbbc"), content="0,5")
  inspect(rfind("ab{2,3}c", "abc"), content="none")
  inspect(rfind("a{2,}", "aaaa"), content="0,4")
  inspect(rfind("a{2,}", "a"), content="none")
  inspect(rfind("(ab)+c", "xababc"), content="1,6")
  inspect(rfind("a*b", "aaab"), content="0,4")
  inspect(rfind("colou?r", "color"), content="0,5")
}

///|
test "escapes" {
  inspect(rfind("a\\.b", "a.b"), content="0,3")
  inspect(rfind("a\\.b", "axb"), content="none")
  inspect(rfind("\\|", "a|b"), content="1,2")
  inspect(rfind("\\[x\\]", "[x]"), content="0,3")
}

///|
test "compile errors" {
  inspect(rfind("a(b", "ab"), content="ERR")
  inspect(rfind("[abc", "a"), content="ERR")
}

///|
test "onetrueawk escapes and classes" {
  inspect(rfind("\\141\\142", "ab"), content="0,2")
  inspect(rfind("\\056", "."), content="0,1")
  inspect(rfind("\\x41", "A"), content="0,1")
  inspect(rfind("[\\60-2\\65-6\\71]", "9"), content="0,1")
  inspect(rfind("[\\60-2\\65-6\\71]", "3"), content="none")
  inspect(rfind("[0\\-9]", "-"), content="0,1")
  inspect(rfind("x[z-a]y", "xy"), content="0,2")
  inspect(rfind("x[z-a]y", "xay"), content="none")
  inspect(rfind("a)", "xa)"), content="1,3")
}

///|
test "matches helper" {
  try {
    let re = Regex::compile("[0-9]+")
    inspect(re.matches("abc123"), content="true")
    inspect(re.matches("abc"), content="false")
  } catch {
    RegexError(_) => inspect("unreachable", content="")
    _ => inspect("unreachable", content="")
  }
}

///|
test "case-sensitive non-ascii literals" {
  inspect(rfind("中", "a中b"), content="1,2")
  inspect(rfind("[\u4E00-\u9FFF]+", "a中文b"), content="1,3")
}

///|
test "shared engine matches fresh searches at every offset" {
  let patterns = [
    "a|ab", "(ab)*", "^a", "a$", "a{0,2}", "[a-z]+", "a*", "x^a", "(a|b)c?",
  ]
  let texts = ["aaab ababa", "ababab", "", "a\naa"]
  for pat in patterns {
    let re = Regex::compile(pat) catch { _ => continue }
    for text in texts {
      let n = text.to_array().length()
      let engine = re.engine_on(text.to_array())
      let mut from = -2
      while from <= n + 2 {
        assert_eq(re.find_in(engine, from), re.find_from(text, from))
        from = from + 1
      }
    }
  }
}
