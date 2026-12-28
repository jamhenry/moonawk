///|
fn locale_env(pairs : Array[(String, String)]) -> Map[String, String] {
  let env : Map[String, String] = Map([])
  let mut i = 0
  while i < pairs.length() {
    let (k, v) = pairs[i]
    env.set(k, v)
    i = i + 1
  }
  env
}

///|
fn locale_bytes(xs : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while i < xs.length() {
    out.push(xs[i].to_byte())
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn locale_for_lang(name : String) -> Locale {
  Locale::resolve(locale_env([("LANG", name)]))
}

///|
fn locale_run(prog : String, input : String, loc : Locale) -> String {
  interpret_with_locale(prog, input, loc) catch {
    AwkError(msg) => "ERR: \{msg}"
    _ => "ERR: signal"
  }
}

///|
fn locale_radix(loc : Locale) -> String {
  if loc.radix() == ',' {
    ","
  } else {
    "."
  }
}

///|
test "locale env precedence and profiles" {
  inspect(locale_radix(Locale::resolve(locale_env([]))), content=".")
  inspect(
    locale_radix(Locale::resolve(locale_env([("LANG", "POSIX")]))),
    content=".",
  )
  inspect(locale_radix(locale_for_lang("C.UTF-8")), content=".")
  inspect(locale_radix(locale_for_lang("en_US.UTF-8")), content=".")
  inspect(locale_radix(locale_for_lang("de_DE.UTF-8")), content=",")
  inspect(locale_radix(locale_for_lang("fr_FR.UTF-8")), content=",")
  inspect(locale_radix(locale_for_lang("de_CH.UTF-8")), content=".")
  inspect(locale_radix(locale_for_lang("fr_CH.UTF-8")), content=".")
  inspect(locale_radix(locale_for_lang("ru_RU.KOI8-R")), content=",")
  inspect(locale_radix(locale_for_lang("ru_RU.koi8-r")), content=",")
  let koi_cat = Locale::resolve(
    locale_env([("LC_CTYPE", "ru_RU.KOI8-R"), ("LC_NUMERIC", "C.UTF-8")]),
  )
  inspect(koi_cat.ctype is Koi8R, content="true")
  inspect(locale_radix(koi_cat), content=".")
  inspect(locale_for_lang("ru_RU.UNKNOWN").ctype is Ascii, content="true")
  // LC_ALL wins over category variables and LANG.
  inspect(
    locale_radix(
      Locale::resolve(
        locale_env([
          ("LC_ALL", "de_DE.UTF-8"),
          ("LC_NUMERIC", "C.UTF-8"),
          ("LC_CTYPE", "C"),
          ("LANG", "en_US.UTF-8"),
        ]),
      ),
    ),
    content=",",
  )
  // An empty LC_ALL is ignored; each category falls back to LANG.
  let cat = Locale::resolve(
    locale_env([
      ("LC_ALL", ""),
      ("LC_NUMERIC", "de_DE.UTF-8"),
      ("LC_CTYPE", "C"),
      ("LC_COLLATE", "en_US.UTF-8"),
      ("LANG", "C.UTF-8"),
    ]),
  )
  inspect(locale_radix(cat), content=",")
  // LC_CTYPE=C keeps byte semantics, LC_COLLATE=en_US.UTF-8 sorts by collation.
  inspect(
    cat.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="2",
  )
  inspect(collate_compare(cat.collate, "a", "B"), content="-1")
  inspect(collate_compare(cat.collate, "B", "a"), content="1")
  // A single category overrides LANG, and LANG supplies the rest.
  let mixed = Locale::resolve(
    locale_env([("LANG", "de_DE.UTF-8"), ("LC_NUMERIC", "C.UTF-8")]),
  )
  inspect(locale_radix(mixed), content=".")
  inspect(
    mixed.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="1",
  )
  inspect(collate_compare(mixed.collate, "a", "B"), content="-1")
  let lang_only = locale_for_lang("de_DE.UTF-8")
  inspect(locale_radix(lang_only), content=",")
  inspect(
    lang_only.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="1",
  )
  // Code set aliases and modifiers.
  inspect(
    locale_for_lang("en_US.utf8")
    .decode(locale_bytes([0xC3, 0xA9]))
    .to_array()
    .length(),
    content="1",
  )
  inspect(
    locale_for_lang("de_DE.UTF-8@euro")
    .decode(locale_bytes([0xC3, 0xA9]))
    .to_array()
    .length(),
    content="1",
  )
  inspect(locale_radix(locale_for_lang("sr_RS.UTF-8@latin")), content=",")
  // Unknown names and code sets fall back to the C profile.
  let unknown = locale_for_lang("xx_YY.KOI8-U")
  inspect(locale_radix(unknown), content=".")
  inspect(
    unknown.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="2",
  )
  inspect(collate_compare(unknown.collate, "a", "B"), content="1")
  inspect(collate_compare(locale_for_lang("C").collate, "a", "B"), content="1")
  inspect(
    collate_compare(locale_for_lang("C.UTF-8").collate, "a", "B"),
    content="1",
  )
}

///|
test "locale profiles: C, C.UTF-8, single-byte and UTF-8 codecs" {
  let posix = Locale::posix()
  let c_utf8 = Locale::c_utf8()
  let c = locale_for_lang("C")
  let utf8 = locale_for_lang("en_US.UTF-8")
  let latin = locale_for_lang("en_US.ISO-8859-1")
  inspect(locale_radix(posix), content=".")
  inspect(
    posix.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="2",
  )
  inspect(posix.encode("é") == locale_bytes([0xE9]), content="true")
  inspect(
    c_utf8.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="1",
  )
  inspect(c_utf8.encode("é") == locale_bytes([0xC3, 0xA9]), content="true")
  inspect(c.decode(locale_bytes([0xE9])).to_array().length(), content="1")
  inspect(
    utf8.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="1",
  )
  inspect(latin.decode(locale_bytes([0xE9])).to_array().length(), content="1")
  inspect(
    latin.decode(locale_bytes([0xC3, 0xA9])).to_array().length(),
    content="2",
  )
  inspect(latin.encode("é") == locale_bytes([0xE9]), content="true")
  let koi8 = locale_for_lang("ru_RU.KOI8-R")
  inspect(
    koi8.decode(locale_bytes([0xCB, 0xCF, 0xD4])) == "кот",
    content="true",
  )
  inspect(
    koi8.encode("кот") == locale_bytes([0xCB, 0xCF, 0xD4]),
    content="true",
  )
  inspect(koi8.complete_bytes(locale_bytes([0xCB, 0xCF])) == 2, content="true")
  // Characters outside a single-byte profile encode as '?'.
  inspect(latin.encode("日") == locale_bytes([0x3F]), content="true")
  inspect(koi8.encode("日") == locale_bytes([0x3F]), content="true")
  // Every byte survives decode/encode in the single-byte profiles.
  let mut b = 0
  while b < 256 {
    let raw = locale_bytes([b])
    if latin.encode(latin.decode(raw)) != raw ||
      koi8.encode(koi8.decode(raw)) != raw ||
      c.encode(c.decode(raw)) != raw ||
      c_utf8.encode(c_utf8.decode(raw)) != raw {
      inspect(b, content="-1")
    }
    b = b + 1
  }
}

///|
test "locale LC_CTYPE: case mapping and character classes" {
  let latin = locale_for_lang("en_US.ISO-8859-1")
  let c = locale_for_lang("C")
  let utf8 = locale_for_lang("en_US.UTF-8")
  inspect(
    locale_run(
      "BEGIN { s = \"\\351t\\351\"; print length(s), substr(s, 2, 1), toupper(s), tolower(\"CAF\\311\") }",
      "", latin,
    ),
    content="3 t ÉTÉ café\n",
  )
  inspect(
    locale_run(
      "BEGIN { s = \"\\351t\\351\"; print length(s), substr(s, 2, 1), toupper(s), tolower(\"CAF\\311\") }",
      "", c,
    ),
    content="3 t éTé cafÉ\n",
  )
  let classes = "BEGIN { print (\"é\" ~ /[[:alpha:]]/), (\"é\" ~ /[[:lower:]]/), (\"É\" ~ /[[:upper:]]/), (\"é\" ~ /[a-z]/) }"
  inspect(locale_run(classes, "", latin), content="1 1 1 1\n")
  inspect(locale_run(classes, "", c), content="0 0 0 0\n")
  inspect(locale_run(classes, "", utf8), content="1 1 1 1\n")
  inspect(
    locale_run(
      "BEGIN { print (\"a\" ~ /[a-z]/), (\"日\" ~ /[[:alpha:]]/) }", "", utf8,
    ),
    content="1 1\n",
  )
  inspect(
    locale_run(
      "BEGIN { print (\"a\" ~ /[a-z]/), (\"日\" ~ /[[:alpha:]]/) }", "", latin,
    ),
    content="1 0\n",
  )
  let koi8 = locale_for_lang("ru_RU.KOI8-R")
  inspect(
    locale_run(
      "BEGIN { s = \"\\313\\317\\324\\243\"; print length(s), toupper(s), tolower(\"\\353\\357\\364\\263\") }",
      "", koi8,
    ),
    content="4 КОТЁ котё\n",
  )
  inspect(
    locale_run(
      "BEGIN { print (\"\\301\" ~ /[[:alpha:]]/), (\"\\301\" ~ /[[:lower:]]/), (\"\\341\" ~ /[[:upper:]]/), (\"\\232\" ~ /[[:space:]]/), (\"\\232\" ~ /[[:cntrl:]]/), (\"\\200\" ~ /[[:cntrl:]]/), (\"\\001\" ~ /[[:cntrl:]]/) }",
      "", koi8,
    ),
    content="1 1 1 1 0 0 1\n",
  )
}

///|
test "locale LC_CTYPE: input decoding drives field splitting and regex" {
  let latin = locale_for_lang("en_US.ISO-8859-1")
  let c = locale_for_lang("C")
  let utf8 = locale_for_lang("en_US.UTF-8")
  let latin_input = latin.decode(locale_bytes([0x63, 0x61, 0x66, 0xE9, 0x0A]))
  let utf8_input = utf8.decode(
    locale_bytes([0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A]),
  )
  let prog = "{ print length($0), ($0 ~ /^[[:alpha:]]+$/), toupper($0), index($0, \"é\") }"
  inspect(locale_run(prog, latin_input, latin), content="4 1 CAFÉ 4\n")
  inspect(locale_run(prog, utf8_input, utf8), content="4 1 CAFÉ 4\n")
  // C treats UTF-8 bytes as two separate characters.
  let c_utf8_input = c.decode(
    locale_bytes([0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A]),
  )
  inspect(locale_run(prog, c_utf8_input, c), content="5 0 CAFÃ© 0\n")
  inspect(
    locale_run(
      "{ print (substr($0, 4, 1) ~ /[[:alpha:]]/), (substr($0, 4, 1) ~ /[A-Z]/) }",
      c_utf8_input, c,
    ),
    content="0 0\n",
  )
  // In Latin-1 both bytes of a UTF-8 sequence are letters: Ã is alpha,
  // © is not.
  let latin_utf8_input = latin.decode(
    locale_bytes([0x63, 0x61, 0x66, 0xC3, 0xA9, 0x0A]),
  )
  inspect(
    locale_run(
      "{ print length($0), (substr($0, 4, 1) ~ /[[:alpha:]]/), (substr($0, 5, 1) ~ /[[:alpha:]]/) }",
      latin_utf8_input, latin,
    ),
    content="5 1 0\n",
  )
  let split_prog = "{ n = split($0, a, \"\"); print n, (a[4] ~ /[[:alpha:]]/) }"
  inspect(locale_run(split_prog, utf8_input, utf8), content="4 1\n")
  inspect(locale_run(split_prog, latin_utf8_input, latin), content="5 1\n")
  inspect(locale_run(split_prog, c_utf8_input, c), content="5 0\n")
  inspect(
    locale_run(
      "BEGIN { FS = \"\" } { print NF, $4, length(substr($0, 4, 1)) }", utf8_input,
      utf8,
    ),
    content="4 é 1\n",
  )
  inspect(
    locale_run("BEGIN { FS = \"\" } { print NF, length($4) }", c_utf8_input, c),
    content="5 1\n",
  )
  inspect(
    locale_run(
      "{ print match($0, /é/), RSTART, RLENGTH, index($0, \"é\") }", utf8_input,
      utf8,
    ),
    content="4 4 1 4\n",
  )
  let koi8 = locale_for_lang("ru_RU.KOI8-R")
  let koi_input = koi8.decode(
    locale_bytes([0xCB, 0xCF, 0xD4, 0x20, 0xC4, 0xCF, 0xCD, 0x0A]),
  )
  inspect(
    locale_run("{ print NF, length($1), $2, toupper($1) }", koi_input, koi8),
    content="2 3 дом КОТ\n",
  )
}

///|
test "locale LC_COLLATE: comparison order" {
  let en = locale_for_lang("en_US.UTF-8")
  let c = locale_for_lang("C")
  let c_utf8 = locale_for_lang("C.UTF-8")
  let prog = "BEGIN { print (\"a\" < \"B\"), (\"B\" < \"a\"), (\"é\" < \"f\"), (\"resume\" < \"résumé\"), (\"résumé\" < \"resumf\"), (\"a\" < \"A\"), (\"ä\" < \"b\") }"
  inspect(locale_run(prog, "", en), content="1 0 1 1 1 1 1\n")
  inspect(locale_run(prog, "", c), content="0 1 0 1 0 0 0\n")
  inspect(locale_run(prog, "", c_utf8), content="0 1 0 1 0 0 0\n")
  // Single-byte locales collate Latin-1 letters by base letter.
  inspect(
    locale_run(
      "BEGIN { print (\"é\" < \"f\"), (\"É\" < \"f\"), (\"a\" < \"B\") }",
      "",
      locale_for_lang("en_US.ISO-8859-1"),
    ),
    content="1 1 1\n",
  )
  // Language tailoring.
  inspect(
    locale_run(
      "BEGIN { print (\"z\" < \"å\"), (\"å\" < \"ä\"), (\"ä\" < \"ö\"), (\"v\" < \"z\"), (\"ö\" < \"b\") }",
      "",
      locale_for_lang("sv_SE.UTF-8"),
    ),
    content="1 1 1 1 0\n",
  )
  inspect(
    locale_run(
      "BEGIN { print (\"z\" < \"å\"), (\"å\" < \"ä\"), (\"ä\" < \"ö\") }",
      "",
      locale_for_lang("fi_FI.UTF-8"),
    ),
    content="1 1 1\n",
  )
  let da_prog = "BEGIN { print (\"z\" < \"æ\"), (\"æ\" < \"ø\"), (\"ø\" < \"å\"), (\"å\" < \"b\") }"
  let da_langs = ["da_DK.UTF-8", "nb_NO.UTF-8", "nn_NO.UTF-8", "no_NO.UTF-8"]
  let mut di = 0
  while di < da_langs.length() {
    inspect(
      locale_run(da_prog, "", locale_for_lang(da_langs[di])),
      content="1 1 1 0\n",
    )
    di = di + 1
  }
  inspect(
    locale_run(
      "BEGIN { print (\"n\" < \"ñ\"), (\"ñ\" < \"o\"), (\"n\" < \"o\") }",
      "",
      locale_for_lang("es_ES.UTF-8"),
    ),
    content="1 1 1\n",
  )
}

///|
test "locale LC_COLLATE: bracket ranges and equivalence classes" {
  let en = locale_for_lang("en_US.UTF-8")
  let c = locale_for_lang("C")
  let c_utf8 = locale_for_lang("C.UTF-8")
  let latin = locale_for_lang("en_US.ISO-8859-1")
  let prog = "BEGIN { print (\"A\" ~ /[a-z]/), (\"B\" ~ /[a-c]/), (\"é\" ~ /[a-z]/), (\"É\" ~ /[a-z]/), (\"F\" ~ /[a-z]/) }"
  inspect(locale_run(prog, "", en), content="1 1 1 1 1\n")
  inspect(locale_run(prog, "", c), content="0 0 0 0 0\n")
  inspect(locale_run(prog, "", c_utf8), content="0 0 0 0 0\n")
  inspect(locale_run(prog, "", latin), content="1 1 1 1 1\n")
  let equiv = "BEGIN { print (\"A\" ~ /[[=a=]]/), (\"á\" ~ /[[=a=]]/), (\"b\" ~ /[[=a=]]/), (\"a\" ~ /[[=á=]]/), (\"a\" ~ /[[.a.]]/), (\"b\" ~ /[[.a.]]/) }"
  inspect(locale_run(equiv, "", en), content="1 1 0 1 1 0\n")
  inspect(
    locale_run(
      "BEGIN { print (\"A\" ~ /[[=a=]]/), (\"á\" ~ /[[=a=]]/), (\"a\" ~ /[[=a=]]/) }",
      "", c_utf8,
    ),
    content="0 0 1\n",
  )
  inspect(
    locale_run("BEGIN { print (\"xy\" ~ /x[z-a]y/) }", "", en),
    content="1\n",
  )
  let re = Regex::compile_locale("[a-z]", en) catch {
    RegexError(_) => {
      inspect("compile failed", content="")
      return
    }
  }
  inspect(re.matches("A"), content="true")
  inspect(re.matches("é"), content="true")
  inspect(re.matches("5"), content="false")
}

///|
test "locale LC_NUMERIC: output, input and conversions" {
  let de = locale_for_lang("de_DE.UTF-8")
  let en = locale_for_lang("en_US.UTF-8")
  let ch = locale_for_lang("de_CH.UTF-8")
  inspect(
    locale_run(
      "BEGIN { print 3.14, 0.01, 12.5 \"\"; printf \"|%.2f|%.1e|%g|%d|%s|\\n\", 3.14159, 1200, 1000.25, \"4,9\", 12.5 }",
      "", de,
    ),
    content="3,14 0,01 12,5\n|3,14|1,2e+03|1000,25|4|12,5|\n",
  )
  inspect(locale_run("BEGIN { print 3.14 }", "", en), content="3.14\n")
  inspect(locale_run("BEGIN { print 3.14 }", "", ch), content="3.14\n")
  inspect(
    locale_run(
      "BEGIN { CONVFMT=\"%.2f\"; x = 1.5; print x \"\"; a[x] = 1; for (k in a) print k }",
      "", de,
    ),
    content="1,50\n1,50\n",
  )
  inspect(
    locale_run("BEGIN { OFMT=\"%.3f\"; print 1.5 }", "", de),
    content="1,500\n",
  )
  inspect(
    locale_run(
      "BEGIN { print (1.5 == 1.5), 1.5, (\"1,5\" + 0), (\"1.5\" + 0), (\" 1,5 \" + 0) }",
      "", de,
    ),
    content="1 1,5 1,5 1,5 1,5\n",
  )
  inspect(
    locale_run(
      "{ print ($1 + 0), ($1 + 1), ($1 == 1.5), ($1 < 2), ($0 == \"1,5\") }", "1,5\n",
      de,
    ),
    content="1,5 2,5 1 1 1\n",
  )
  inspect(
    locale_run(
      "BEGIN { printf \"[%*s][%.*f]\\n\", \"4,9\", \"x\", \"2,5\", 3.14159 }", "",
      de,
    ),
    content="[   x][3,14]\n",
  )
  // %c treats numeric strings with the locale radix as numbers.
  inspect(locale_run("{ printf \"%c\", $1 }", "233,7\n", de), content="é")
  inspect(locale_run("{ printf \"%c\", $1 }", "233,7\n", en), content="2")
  inspect(format_double(3.5, "%.2f", radix=','), content="3,50")
  inspect(format_number(1.5, "%.2f", radix=','), content="1,50")
  // Command-line style assignment goes through the locale radix.
  let prog = parse_program_locale("BEGIN { print x + 1, (x == 1.5) }", de) catch {
    ParseError(_) => {
      inspect("parse failed", content="")
      return
    }
  }
  let it = Interp::new(prog, [], locale=de)
  it.assign_global("x", "1,5") catch {
    AwkError(_) => ()
    _ => ()
  }
  it.run() catch {
    AwkError(_) => ()
    _ => ()
  }
  inspect(it.output(), content="2,5 1\n")
  inspect(
    locale_run(
      "BEGIN { CONVFMT = \"%.2f\"; x = 1.23; print (x == \"1,23\"), (x == \"1.23\"), (\"1,5\" < 2) }",
      "", de,
    ),
    content="1 0 1\n",
  )
}

///|
test "locale LC_MESSAGES and error diagnostics stay English" {
  let de = locale_for_lang("de_DE.UTF-8")
  inspect(
    locale_run("{ print length(1, 2) }", "x\n", de),
    content="ERR: length: too many arguments",
  )
  inspect(
    locale_run("BEGIN { 1 + }", "", de),
    content="ERR: line 1: illegal statement",
  )
  inspect(
    Locale::resolve(locale_env([("LANG", "de_DE.UTF-8")])).radix().to_string(),
    content=",",
  )
}
