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
  inspect(rfind("a*a*a*a*b", "aaab"), content="0,4")
  inspect(rfind("a*a*a*a*b", "aaaa"), content="none")
  inspect(rfind("a{2}a{3}", "aaaaa"), content="0,5")
  inspect(rfind("a{2}a{3}", "aaaa"), content="none")
  inspect(rfind("a*b*", "aaabbb"), content="0,6")
  let pairs = [
    ("a*a*a*a*b", "a*()a*()a*()a*b"),
    ("a{2}a{3}a{1,2}", "a{2}()a{3}()a{1,2}"),
    ("a{1,2}a{2,3}b", "a{1,2}()a{2,3}b"),
    ("a+aa*a", "a+()a()a*()a"),
    ("[ab]{1,2}[ab]*a", "[ab]{1,2}()[ab]*()a"),
    ("[ab]{1,2}[cd]*", "[ab]{1,2}()[cd]*"),
    ("(ab){1,2}(ab){2,3}", "(ab){1,2}()(ab){2,3}"),
    ("a{0}a{0}", "a{0}()a{0}"),
  ]
  let samples = [
    "", "a", "aa", "aaa", "aaaa", "aaaaa", "aaaaaa", "aaaaaaa", "b", "ab", "aab",
    "aaab", "aaaab", "aaaaaab", "abba", "abababab", "abaabb", "bbbabaa",
  ]
  try {
    match Regex::compile("a{2}a{3}").root.kind {
      NRepeat(_, min, max) => assert_true(min == 5 && max == 5)
      _ => assert_true(false)
    }
    match Regex::compile("a*a*a*a*b").root.kind {
      NConcat(items) => assert_eq(items.length(), 2)
      _ => assert_true(false)
    }
    match Regex::compile("a{2}b{3}").root.kind {
      NConcat(items) => assert_eq(items.length(), 2)
      _ => assert_true(false)
    }
    match Regex::compile("a{2147483647}a{2}").root.kind {
      NConcat(items) => assert_eq(items.length(), 2)
      _ => assert_true(false)
    }
    for pair in pairs {
      let merged_re = Regex::compile(pair.0)
      let ref_re = Regex::compile(pair.1)
      for text in samples {
        let mut from = 0
        while from <= 2 {
          assert_eq(
            merged_re.find_from(text, from),
            ref_re.find_from(text, from),
          )
          from = from + 1
        }
      }
    }
  } catch {
    RegexError(_) => assert_true(false)
    _ => assert_true(false)
  }
}

///|
test "escapes" {
  inspect(rfind("a\\.b", "a.b"), content="0,3")
  inspect(rfind("a\\.b", "axb"), content="none")
  inspect(rfind("\\|", "a|b"), content="1,2")
  inspect(rfind("\\[x\\]", "[x]"), content="0,3")
  inspect(rfind("\\u41", "A"), content="0,1")
  inspect(rfind("\\u1F600", "\u{1F600}"), content="0,1")
  inspect(rfind("\\u110000", "\u{FFFD}"), content="0,1")
  inspect(rfind("\\uD800", "\u{FFFD}"), content="0,1")
  inspect(rfind("\\x00", "\u{0}"), content="0,1")
  inspect(rfind("\\000", "\u{0}"), content="0,1")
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
