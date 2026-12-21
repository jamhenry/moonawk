///|
fn utf8_bytes(xs : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while i < xs.length() {
    out.push(xs[i].to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
test "utf8 decode and encode" {
  inspect(bytes_to_string(utf8_bytes([0xE7, 0x8E, 0xB0])), content="现")
  inspect(bytes_to_string(utf8_bytes([0xC3, 0xA9])), content="é")
  inspect(bytes_to_string(utf8_bytes([0xF0, 0x9F, 0x98, 0x80])), content="😀")
  inspect(
    bytes_to_string(utf8_bytes([0x61, 0xC0, 0x80, 0x62])) ==
    String::from_array([
      'a',
      (0xDCC0).unsafe_to_char(),
      (0xDC80).unsafe_to_char(),
      'b',
    ]),
    content="true",
  )
  inspect(
    bytes_to_string(utf8_bytes([0x61, 0xC0, 0x80, 0x62])).to_array().length(),
    content="4",
  )
  inspect(string_to_bytes("现").to_array().length(), content="3")
  inspect(
    string_to_bytes("😀") == utf8_bytes([0xF0, 0x9F, 0x98, 0x80]),
    content="true",
  )
  inspect(
    string_to_bytes("\u{FFFD}") == utf8_bytes([0xEF, 0xBF, 0xBD]),
    content="true",
  )
  // Ill-formed sequences survive a decode/encode round trip byte for byte.
  let cases = [
    [0x61, 0xC0, 0x80, 0x62],
    [0xED, 0xA0, 0x80],
    [0xF4, 0x90, 0x80, 0x80],
    [0xFF, 0x80, 0xC3],
    [0x61, 0xE7, 0x8E, 0xB0, 0xF0, 0x9F, 0x98, 0x80, 0x00],
  ]
  let mut i = 0
  while i < cases.length() {
    let b = utf8_bytes(cases[i])
    inspect(string_to_bytes(bytes_to_string(b)) == b, content="true")
    i = i + 1
  }
}

///|
test "utf8 complete chunk prefix" {
  inspect(utf8_complete_len(utf8_bytes([])), content="0")
  inspect(utf8_complete_len(utf8_bytes([0x61, 0xC3, 0xA9])), content="3")
  inspect(utf8_complete_len(utf8_bytes([0x61, 0xE7, 0x8E])), content="1")
  inspect(utf8_complete_len(utf8_bytes([0xE7, 0x8E])), content="0")
  inspect(utf8_complete_len(utf8_bytes([0xF0, 0x9F, 0x98])), content="0")
  inspect(utf8_complete_len(utf8_bytes([0x61, 0xFF])), content="2")
  inspect(
    Locale::c_utf8().complete_bytes(utf8_bytes([0xE7, 0x8E])),
    content="0",
  )
  inspect(Locale::posix().complete_bytes(utf8_bytes([0xE7, 0x8E])), content="2")
}

///|
test "utf8 string builtins" {
  let zh = "现在是时候了\n"
  inspect(run_awk("{ print length($0) }", zh), content="6\n")
  inspect(run_awk("{ print substr($0, 2, 3) }", zh), content="在是时\n")
  inspect(run_awk("{ print index($0, \"在是\") }", zh), content="2\n")
  inspect(
    run_awk("{ print match($0, /在是/), RSTART, RLENGTH }", zh),
    content="2 2 2\n",
  )
  inspect(
    run_awk("BEGIN { FS=\"\" } { print NF, $1, $2 }", "😀🖕\n"),
    content="2 😀 🖕\n",
  )
  inspect(
    run_awk("{ n = gsub(/./, \"x\"); print n, $0 }", "Сейчас\n"),
    content="6 xxxxxx\n",
  )
  inspect(
    run_awk("{ print match($0, /[α-ω]+/), RSTART, RLENGTH }", "Τωρα\n"),
    content="2 2 3\n",
  )
  inspect(
    run_awk("{ print $0 ~ /[ぁ-え]/ }", "すべての善人のために\n"),
    content="0\n",
  )
  inspect(run_awk("{ print index($0, \"\") }", "abc\n"), content="1\n")
  inspect(run_awk("{ print index($0, \"\") }", "\n"), content="0\n")
  inspect(run_awk("BEGIN { print \"\\u65E5\\u672C\" }", ""), content="日本\n")
}

///|
test "utf8 ill-formed bytes count as characters" {
  let bad = bytes_to_string(utf8_bytes([0x61, 0xC0, 0x80, 0x62]))
  let utf8 = Locale::c_utf8()
  inspect(
    interpret_with_locale(
      "{ print length($0), ($0 ~ /b/), index($0, \"b\") }",
      bad + "\n",
      utf8,
    ),
    content="4 1 4\n",
  )
  inspect(
    interpret_with_locale(
      "{ n = gsub(/./, \"+\"); print n, $0 }",
      bad + "\n",
      utf8,
    ),
    content="4 ++++\n",
  )
  let surrogate = bytes_to_string(utf8_bytes([0xED, 0xA0, 0x80]))
  inspect(
    interpret_with_locale("{ print length($0) }", surrogate + "\n", utf8),
    content="3\n",
  )
  inspect(
    interpret_with_locale("{ print $0 ~ /[\\ud800]/ }", surrogate + "\n", utf8),
    content="0\n",
  )
}

///|
test "utf8 printf" {
  inspect(
    format_values(
      "[%5.2s][%-5.2s]",
      [VStr("现在abc"), VStr("现在abc")],
      "%.6g",
    ),
    content="[   现在][现在   ]",
  )
  inspect(
    format_values("[%.2s]", [VStr("😀🖕x")], "%.6g"),
    content="[😀🖕]",
  )
  inspect(
    format_values("[%5s]", [VStr("Сейчас")], "%.6g"),
    content="[Сейчас]",
  )
  inspect(
    format_values("%c %c", [VNum(26085.0), VStr("😀x")], "%.6g"),
    content="日 😀",
  )
  inspect(format_values("%c", [VNum(-1.0)], "%.6g"), content="\u{FFFD}")
  inspect(format_values("%c", [VNum(128512.0)], "%.6g"), content="😀")
}

///|
test "unicode case conversion" {
  inspect(
    run_awk(
      "BEGIN { print toupper(\"Dürst δ ж ς\"), tolower(\"DÜRST Δ Ж Σ\") }",
      "",
    ),
    content="DÜRST Δ Ж Σ dürst δ ж σ\n",
  )
  inspect(
    run_awk("BEGIN { print toupper(\"abc\"), tolower(\"ABC\") }", ""),
    content="ABC abc\n",
  )
}
