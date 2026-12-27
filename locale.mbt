///|
/// POSIX.1-2017 locale profiles.
///
/// A `Locale` captures the three properties awk takes from the environment:
/// the character type (single-byte or UTF-8 character semantics and case
/// mapping), the collation order, and the LC_NUMERIC radix character.
/// Locale names are resolved against built-in deterministic profiles rather
/// than the host's locale archive, so behavior is identical on every host.
priv enum CtypeKind {
  Ascii
  Latin1
  Koi8R
  Unicode
}

///|
priv enum CollateKind {
  C
  Lang(String)
}

///|
struct Locale {
  ctype : CtypeKind
  collate : CollateKind
  radix : Char
}

///|
/// The POSIX "C" locale: ASCII character semantics, code-point collation,
/// period as the decimal point.
pub fn Locale::posix() -> Locale {
  { ctype: Ascii, collate: C, radix: '.', }
}

///|
/// The C.UTF-8 profile: UTF-8 character semantics and code-point collation,
/// equivalent to running in the "C.UTF-8" locale.
pub fn Locale::c_utf8() -> Locale {
  { ctype: Unicode, collate: C, radix: '.', }
}

///|
/// The decimal point character of the locale.
pub fn Locale::radix(self : Locale) -> Char {
  self.radix
}

///|
/// Resolves the effective locale from the process environment (LC_ALL, then
/// the category variable, then LANG, defaulting to C).
pub fn Locale::from_env() -> Locale {
  let env : Map[String, String] = Map([])
  for k, v in @env.get_env_vars() {
    env.set(k, v)
  }
  Locale::resolve(env)
}

///|
/// Resolves the effective locale from an environment map, one category at a
/// time: LC_ALL (when non-empty) overrides LC_CTYPE, LC_COLLATE and
/// LC_NUMERIC, each falling back to LANG, then to the C locale.
pub fn Locale::resolve(env : Map[String, String]) -> Locale {
  let ctype_name = category_locale(env, "LC_CTYPE")
  let collate_name = category_locale(env, "LC_COLLATE")
  let numeric_name = category_locale(env, "LC_NUMERIC")
  let (ct, _, _) = locale_profile(ctype_name)
  let (_, col, _) = locale_profile(collate_name)
  let (_, _, radix) = locale_profile(numeric_name)
  { ctype: ct, collate: col, radix, }
}

///|
fn env_nonempty(env : Map[String, String], key : String) -> String? {
  match env.get(key) {
    Some(v) => if v.length() > 0 { Some(v) } else { None }
    None => None
  }
}

///|
fn category_locale(env : Map[String, String], category : String) -> String {
  match env_nonempty(env, "LC_ALL") {
    Some(v) => return v
    None => ()
  }
  match env_nonempty(env, category) {
    Some(v) => return v
    None => ()
  }
  match env_nonempty(env, "LANG") {
    Some(v) => v
    None => "C"
  }
}

///|
fn ascii_lower_string(s : String) -> String {
  let cs = s.to_array()
  let sb = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c >= 'A' && c <= 'Z' {
      sb.write_char((c.to_int() + 32).unsafe_to_char())
    } else {
      sb.write_char(c)
    }
    i = i + 1
  }
  sb.to_string()
}

///|
fn normalize_codeset(s : String) -> String {
  let cs = s.to_array()
  let sb = StringBuilder()
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if c >= 'A' && c <= 'Z' {
      sb.write_char((c.to_int() + 32).unsafe_to_char())
    } else if (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') {
      sb.write_char(c)
    }
    i = i + 1
  }
  sb.to_string()
}

///|
fn is_all_letters(s : String) -> Bool {
  let cs = s.to_array()
  if cs.length() == 0 {
    return false
  }
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if !((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')) {
      return false
    }
    i = i + 1
  }
  true
}

///|
fn is_alnum_ascii(s : String) -> Bool {
  let cs = s.to_array()
  if cs.length() == 0 {
    return false
  }
  let mut i = 0
  while i < cs.length() {
    let c = cs[i]
    if !((c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9')) {
      return false
    }
    i = i + 1
  }
  true
}

///|
/// Parses a locale name of the form
/// `language[_territory][.codeset][@modifier]` into its category profile.
/// Unknown names or codesets yield the C profile for that category, the way
/// a failing setlocale() call leaves the category unchanged at C.
fn locale_profile(name : String) -> (CtypeKind, CollateKind, Char) {
  let cs = name.to_array()
  let mut end = cs.length()
  let mut i = 0
  while i < cs.length() {
    if cs[i] == '@' {
      end = i
      break
    }
    i = i + 1
  }
  let mut dot = -1
  let mut j = 0
  while j < end {
    if cs[j] == '.' {
      dot = j
      break
    }
    j = j + 1
  }
  let base_end = if dot >= 0 { dot } else { end }
  let base = String::from_array(cs[0:base_end])
  let codeset = if dot >= 0 { String::from_array(cs[dot + 1:end]) } else { "" }
  let base_lower = ascii_lower_string(base)
  let code = normalize_codeset(codeset)
  if base_lower == "c" || base_lower == "posix" {
    if code == "utf8" {
      return (Unicode, C, '.')
    }
    return (Ascii, C, '.')
  }
  // language[_territory[_variant...]]
  let parts : Array[String] = []
  let mut start = 0
  let mut k = 0
  while k <= base.length() {
    let bcs = base.to_array()
    if k == bcs.length() || bcs[k] == '_' {
      parts.push(String::from_array(bcs[start:k]))
      start = k + 1
      if k == bcs.length() {
        break
      }
    }
    k = k + 1
  }
  if parts.length() == 0 {
    return (Ascii, C, '.')
  }
  let lang_raw = parts[0]
  if !is_all_letters(lang_raw) || lang_raw.length() < 2 || lang_raw.length() > 3 {
    return (Ascii, C, '.')
  }
  let mut p = 1
  while p < parts.length() {
    if !is_alnum_ascii(parts[p]) {
      return (Ascii, C, '.')
    }
    p = p + 1
  }
  let territory = if parts.length() >= 2 {
    ascii_lower_string(parts[1])
  } else {
    ""
  }
  let lang = ascii_lower_string(lang_raw)
  let ctype = if code == "utf8" {
    Unicode
  } else if code == "" || code == "iso88591" || code == "latin1" {
    Latin1
  } else if code == "ascii" || code == "usascii" || code == "ansix341968" {
    Ascii
  } else if code == "koi8r" {
    Koi8R
  } else {
    return (Ascii, C, '.')
  }
  (ctype, Lang(lang), decimal_radix(lang, territory))
}

///|
/// Built-in radix character per language, with the Swiss exception using a
/// period.
fn decimal_radix(lang : String, territory : String) -> Char {
  if territory == "ch" {
    return '.'
  }
  match lang {
    "af"
    | "az"
    | "be"
    | "bg"
    | "bs"
    | "ca"
    | "cs"
    | "da"
    | "de"
    | "el"
    | "es"
    | "et"
    | "eu"
    | "fi"
    | "fo"
    | "fr"
    | "gl"
    | "hr"
    | "hu"
    | "hy"
    | "id"
    | "is"
    | "it"
    | "ka"
    | "kk"
    | "ky"
    | "lb"
    | "lt"
    | "lv"
    | "mk"
    | "nb"
    | "nl"
    | "nn"
    | "no"
    | "pl"
    | "pt"
    | "ro"
    | "ru"
    | "sk"
    | "sl"
    | "sq"
    | "sr"
    | "sv"
    | "tg"
    | "tr"
    | "uk"
    | "uz"
    | "vi" => ','
    _ => '.'
  }
}

///|
/// Decodes external bytes into the interpreter's internal character string
/// using the locale's character type.
pub fn Locale::decode(self : Locale, bytes : Bytes) -> String {
  match self.ctype {
    Unicode => bytes_to_string(bytes)
    Koi8R => decode_koi8r(bytes)
    Ascii | Latin1 => decode_single_byte(bytes)
  }
}

///|
/// Encodes an internal character string into external bytes using the
/// locale's character type.
pub fn Locale::encode(self : Locale, s : String) -> Bytes {
  match self.ctype {
    Unicode => string_to_bytes(s)
    Koi8R => encode_koi8r(s)
    Ascii | Latin1 => encode_single_byte(s)
  }
}

///|
/// Length of the complete-character prefix of a raw input chunk for this
/// locale; trailing bytes of a split character wait for the next chunk.
fn Locale::complete_bytes(self : Locale, bytes : Bytes) -> Int32 {
  match self.ctype {
    Unicode => utf8_complete_len(bytes)
    Ascii | Latin1 | Koi8R => bytes.length()
  }
}

///|
fn decode_single_byte(bytes : Bytes) -> String {
  let sb = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    sb.write_char(bytes[i].to_int().unsafe_to_char())
    i = i + 1
  }
  sb.to_string()
}

///|
fn encode_single_byte(s : String) -> Bytes {
  let cs = s.to_array()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < cs.length() {
    let cp = cs[i].to_int()
    if cp >= 0 && cp <= 0xFF {
      bs.push(cp.to_byte())
    } else if cp >= 0xDC80 && cp <= 0xDCFF {
      bs.push((cp - 0xDC00).to_byte())
    } else {
      bs.push((0x3F).to_byte())
    }
    i = i + 1
  }
  Bytes::from_array(bs)
}

///|
/// Code points for KOI8-R bytes 0x80..0xFF (index 0 is byte 0x80).
let koi8r_high_cps : ReadOnlyArray[Int32] = [
  0x2500, 0x2502, 0x250C, 0x2510, 0x2514, 0x2518, 0x251C, 0x2524, 0x252C, 0x2534,
  0x253C, 0x2580, 0x2584, 0x2588, 0x258C, 0x2590, 0x2591, 0x2592, 0x2593, 0x2320,
  0x25A0, 0x2219, 0x221A, 0x2248, 0x2264, 0x2265, 0xA0, 0x2321, 0xB0, 0xB2, 0xB7,
  0xF7, 0x2550, 0x2551, 0x2552, 0x451, 0x2553, 0x2554, 0x2555, 0x2556, 0x2557, 0x2558,
  0x2559, 0x255A, 0x255B, 0x255C, 0x255D, 0x255E, 0x255F, 0x2560, 0x2561, 0x401,
  0x2562, 0x2563, 0x2564, 0x2565, 0x2566, 0x2567, 0x2568, 0x2569, 0x256A, 0x256B,
  0x256C, 0xA9, 0x44E, 0x430, 0x431, 0x446, 0x434, 0x435, 0x444, 0x433, 0x445, 0x438,
  0x439, 0x43A, 0x43B, 0x43C, 0x43D, 0x43E, 0x43F, 0x44F, 0x440, 0x441, 0x442, 0x443,
  0x436, 0x432, 0x44C, 0x44B, 0x437, 0x448, 0x44D, 0x449, 0x447, 0x44A, 0x42E, 0x410,
  0x411, 0x426, 0x414, 0x415, 0x424, 0x413, 0x425, 0x418, 0x419, 0x41A, 0x41B, 0x41C,
  0x41D, 0x41E, 0x41F, 0x42F, 0x420, 0x421, 0x422, 0x423, 0x416, 0x412, 0x42C, 0x42B,
  0x417, 0x428, 0x42D, 0x429, 0x427, 0x42A,
]

///|
fn koi8r_high_index_of(cp : Int32) -> Int32 {
  let mut i = 0
  while i < koi8r_high_cps.length() {
    if koi8r_high_cps[i] == cp {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn koi8r_byte_for_cp(cp : Int32) -> Byte {
  if cp >= 0 && cp < 0x80 {
    cp.to_byte()
  } else if cp >= 0xDC80 && cp <= 0xDCFF {
    (cp - 0xDC00).to_byte()
  } else {
    let idx = koi8r_high_index_of(cp)
    if idx >= 0 {
      (0x80 + idx).to_byte()
    } else {
      (0x3F).to_byte()
    }
  }
}

///|
fn decode_koi8r(bytes : Bytes) -> String {
  let sb = StringBuilder()
  let mut i = 0
  while i < bytes.length() {
    let b = bytes[i].to_int()
    let cp = if b < 0x80 { b } else { koi8r_high_cps[b - 0x80] }
    sb.write_char(cp.unsafe_to_char())
    i = i + 1
  }
  sb.to_string()
}

///|
fn encode_koi8r(s : String) -> Bytes {
  let cs = s.to_array()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < cs.length() {
    bs.push(koi8r_byte_for_cp(cs[i].to_int()))
    i = i + 1
  }
  Bytes::from_array(bs)
}

///|
/// Appends the external byte encoding of one logical character. Used when
/// rebuilding raw byte buffers (string literals, command-line assignments)
/// before decoding them with the locale.
fn locale_push_char_bytes(
  bs : Array[Byte],
  locale : Locale,
  cp : Int32,
) -> Unit {
  match locale.ctype {
    Unicode => push_utf8_bytes(bs, cp)
    Koi8R => bs.push(koi8r_byte_for_cp(cp))
    Ascii | Latin1 =>
      if cp >= 0 && cp <= 0xFF {
        bs.push(cp.to_byte())
      } else if cp >= 0xDC80 && cp <= 0xDCFF {
        bs.push((cp - 0xDC00).to_byte())
      } else {
        bs.push((0x3F).to_byte())
      }
  }
}

// ---------------------------------------------------------------------------
// Character classes and case mapping per LC_CTYPE.

///|
/// Simple case conversion per LC_CTYPE.
fn ctype_convert_case(ctype : CtypeKind, s : String, upper : Bool) -> String {
  match ctype {
    Unicode => case_convert(s, upper)
    Ascii => {
      let cs = s.to_array()
      let sb = StringBuilder()
      let mut i = 0
      while i < cs.length() {
        let c = cs[i]
        let cp = c.to_int()
        if upper && cp >= 97 && cp <= 122 {
          sb.write_char((cp - 32).unsafe_to_char())
        } else if !upper && cp >= 65 && cp <= 90 {
          sb.write_char((cp + 32).unsafe_to_char())
        } else {
          sb.write_char(c)
        }
        i = i + 1
      }
      sb.to_string()
    }
    Latin1 => {
      let cs = s.to_array()
      let sb = StringBuilder()
      let mut i = 0
      while i < cs.length() {
        let c = cs[i]
        let cp = c.to_int()
        let mapped = if upper {
          if cp >= 97 && cp <= 122 {
            cp - 32
          } else if (cp >= 0xE0 && cp <= 0xF6) || (cp >= 0xF8 && cp <= 0xFE) {
            cp - 32
          } else {
            cp
          }
        } else if cp >= 65 && cp <= 90 {
          cp + 32
        } else if (cp >= 0xC0 && cp <= 0xD6) || (cp >= 0xD8 && cp <= 0xDE) {
          cp + 32
        } else {
          cp
        }
        sb.write_char(mapped.unsafe_to_char())
        i = i + 1
      }
      sb.to_string()
    }
    Koi8R => {
      let cs = s.to_array()
      let sb = StringBuilder()
      let mut i = 0
      while i < cs.length() {
        let c = cs[i]
        let cp = c.to_int()
        let mapped = if upper {
          if (cp >= 97 && cp <= 122) || (cp >= 0x430 && cp <= 0x44F) {
            cp - 32
          } else if cp == 0x451 {
            cp - 80
          } else {
            cp
          }
        } else if (cp >= 65 && cp <= 90) || (cp >= 0x410 && cp <= 0x42F) {
          cp + 32
        } else if cp == 0x401 {
          cp + 80
        } else {
          cp
        }
        sb.write_char(mapped.unsafe_to_char())
        i = i + 1
      }
      sb.to_string()
    }
  }
}

///|
fn ctype_class_matches(ctype : CtypeKind, name : String, c : Char) -> Bool {
  let cp = c.to_int()
  match ctype {
    Ascii => ascii_class_matches(name, cp)
    Latin1 => latin1_class_matches(name, cp)
    Koi8R => koi8r_class_matches(name, cp)
    Unicode => unicode_class_matches(name, cp)
  }
}

///|
fn koi8r_class_matches(name : String, cp : Int32) -> Bool {
  let upper = is_ascii_upper_cp(cp) ||
    cp == 0x401 ||
    (cp >= 0x410 && cp <= 0x42F)
  let lower = is_ascii_lower_cp(cp) ||
    cp == 0x451 ||
    (cp >= 0x430 && cp <= 0x44F)
  let alpha = upper || lower
  let digit = is_ascii_digit_cp(cp)
  let graph = (cp >= 33 && cp <= 126) ||
    (koi8r_high_index_of(cp) >= 0 && cp != 0xA0)
  match name {
    "alpha" => alpha
    "digit" => digit
    "alnum" => alpha || digit
    "upper" => upper
    "lower" => lower
    "space" => cp == 32 || (cp >= 9 && cp <= 13) || cp == 0xA0
    "blank" => cp == 32 || cp == 9 || cp == 0xA0
    "cntrl" => cp < 32 || cp == 127
    "print" => (cp >= 32 && cp <= 126) || koi8r_high_index_of(cp) >= 0
    "graph" => graph
    "punct" => graph && !alpha && !digit
    "xdigit" => is_ascii_hex_cp(cp)
    _ => false
  }
}

///|
fn is_ascii_upper_cp(cp : Int32) -> Bool {
  cp >= 65 && cp <= 90
}

///|
fn is_ascii_lower_cp(cp : Int32) -> Bool {
  cp >= 97 && cp <= 122
}

///|
fn is_ascii_digit_cp(cp : Int32) -> Bool {
  cp >= 48 && cp <= 57
}

///|
fn is_ascii_hex_cp(cp : Int32) -> Bool {
  is_ascii_digit_cp(cp) || (cp >= 65 && cp <= 70) || (cp >= 97 && cp <= 102)
}

///|
fn is_latin1_upper(cp : Int32) -> Bool {
  is_ascii_upper_cp(cp) ||
  (cp >= 0xC0 && cp <= 0xD6) ||
  (cp >= 0xD8 && cp <= 0xDE)
}

///|
fn is_latin1_lower(cp : Int32) -> Bool {
  is_ascii_lower_cp(cp) ||
  (cp >= 0xDF && cp <= 0xF6) ||
  (cp >= 0xF8 && cp <= 0xFF)
}

///|
fn ascii_class_matches(name : String, cp : Int32) -> Bool {
  let upper = is_ascii_upper_cp(cp)
  let lower = is_ascii_lower_cp(cp)
  let alpha = upper || lower
  let digit = is_ascii_digit_cp(cp)
  match name {
    "alpha" => alpha
    "digit" => digit
    "alnum" => alpha || digit
    "upper" => upper
    "lower" => lower
    "space" => cp == 32 || (cp >= 9 && cp <= 13)
    "blank" => cp == 32 || cp == 9
    "cntrl" => cp < 32 || cp == 127
    "print" => cp >= 32 && cp <= 126
    "graph" => cp >= 33 && cp <= 126
    "punct" => cp >= 33 && cp <= 126 && !alpha && !digit
    "xdigit" => is_ascii_hex_cp(cp)
    _ => false
  }
}

///|
fn latin1_class_matches(name : String, cp : Int32) -> Bool {
  if cp > 0xFF {
    return false
  }
  let upper = is_latin1_upper(cp)
  let lower = is_latin1_lower(cp)
  let alpha = upper || lower || cp == 0xAA || cp == 0xB5 || cp == 0xBA
  let digit = is_ascii_digit_cp(cp)
  match name {
    "alpha" => alpha
    "digit" => digit
    "alnum" => alpha || digit
    "upper" => upper
    "lower" => lower
    "space" => cp == 32 || (cp >= 9 && cp <= 13) || cp == 0xA0
    "blank" => cp == 32 || cp == 9 || cp == 0xA0
    "cntrl" => cp < 32 || cp == 127 || (cp >= 0x80 && cp <= 0x9F)
    "print" => (cp >= 32 && cp <= 126) || (cp >= 0xA0 && cp <= 0xFF)
    "graph" => (cp >= 33 && cp <= 126) || (cp >= 0xA1 && cp <= 0xFF)
    "punct" =>
      if (cp >= 33 && cp <= 126) || (cp >= 0xA1 && cp <= 0xFF) {
        !alpha && !digit
      } else {
        false
      }
    "xdigit" => is_ascii_hex_cp(cp)
    _ => false
  }
}

///|
fn is_known_class_name(name : String) -> Bool {
  match name {
    "alpha"
    | "digit"
    | "alnum"
    | "upper"
    | "lower"
    | "space"
    | "blank"
    | "cntrl"
    | "print"
    | "graph"
    | "punct"
    | "xdigit" => true
    _ => false
  }
}

///|
fn unicode_digit_cp(cp : Int32) -> Bool {
  if is_ascii_digit_cp(cp) {
    return true
  }
  (cp >= 0x0660 && cp <= 0x0669) ||
  (cp >= 0x06F0 && cp <= 0x06F9) ||
  (cp >= 0x07C0 && cp <= 0x07C9) ||
  (cp >= 0x0966 && cp <= 0x096F) ||
  (cp >= 0x09E6 && cp <= 0x09EF) ||
  (cp >= 0x0A66 && cp <= 0x0A6F) ||
  (cp >= 0x0AE6 && cp <= 0x0AEF) ||
  (cp >= 0x0B66 && cp <= 0x0B6F) ||
  (cp >= 0x0BE6 && cp <= 0x0BEF) ||
  (cp >= 0x0C66 && cp <= 0x0C6F) ||
  (cp >= 0x0CE6 && cp <= 0x0CEF) ||
  (cp >= 0x0D66 && cp <= 0x0D6F) ||
  (cp >= 0x0DE6 && cp <= 0x0DEF) ||
  (cp >= 0x0E50 && cp <= 0x0E59) ||
  (cp >= 0x0ED0 && cp <= 0x0ED9) ||
  (cp >= 0x0F20 && cp <= 0x0F29) ||
  (cp >= 0x1040 && cp <= 0x1049) ||
  (cp >= 0x1090 && cp <= 0x1099) ||
  (cp >= 0x17E0 && cp <= 0x17E9) ||
  (cp >= 0x1810 && cp <= 0x1819) ||
  (cp >= 0x1946 && cp <= 0x194F) ||
  (cp >= 0x19D0 && cp <= 0x19D9) ||
  (cp >= 0x1A80 && cp <= 0x1A89) ||
  (cp >= 0x1A90 && cp <= 0x1A99) ||
  (cp >= 0x1B50 && cp <= 0x1B59) ||
  (cp >= 0x1BB0 && cp <= 0x1BB9) ||
  (cp >= 0x1C40 && cp <= 0x1C49) ||
  (cp >= 0x1C50 && cp <= 0x1C59) ||
  (cp >= 0xA620 && cp <= 0xA629) ||
  (cp >= 0xA8D0 && cp <= 0xA8D9) ||
  (cp >= 0xA900 && cp <= 0xA909) ||
  (cp >= 0xA9D0 && cp <= 0xA9D9) ||
  (cp >= 0xA9F0 && cp <= 0xA9F9) ||
  (cp >= 0xAA50 && cp <= 0xAA59) ||
  (cp >= 0xABF0 && cp <= 0xABF9) ||
  (cp >= 0xFF10 && cp <= 0xFF19)
}

///|
fn unicode_is_space_cp(cp : Int32) -> Bool {
  cp == 32 ||
  (cp >= 9 && cp <= 13) ||
  cp == 0x85 ||
  cp == 0xA0 ||
  cp == 0x1680 ||
  (cp >= 0x2000 && cp <= 0x200A) ||
  cp == 0x2028 ||
  cp == 0x2029 ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000
}

///|
fn unicode_is_blank_cp(cp : Int32) -> Bool {
  cp == 32 ||
  cp == 9 ||
  cp == 0xA0 ||
  cp == 0x1680 ||
  (cp >= 0x2000 && cp <= 0x200A) ||
  cp == 0x202F ||
  cp == 0x205F ||
  cp == 0x3000
}

///|
/// Letter predicate covering ASCII, everything with a Unicode case mapping,
/// and the uncased script blocks (Hebrew, Arabic, Indic, kana, Han, Hangul,
/// and others).
fn unicode_is_letter_cp(cp : Int32) -> Bool {
  if (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122) {
    return true
  }
  if cp >= 0x80 {
    if case_map_lookup(case_upper_runs, cp) != cp ||
      case_map_lookup(case_lower_runs, cp) != cp {
      return true
    }
  }
  (cp >= 0xAA && cp <= 0xAA) ||
  (cp >= 0xBA && cp <= 0xBA) ||
  (cp >= 0xB5 && cp <= 0xB5) ||
  (cp >= 0x5D0 && cp <= 0x5EA) ||
  (cp >= 0x5EF && cp <= 0x5F2) ||
  (cp >= 0x620 && cp <= 0x64A) ||
  (cp >= 0x66E && cp <= 0x66F) ||
  (cp >= 0x671 && cp <= 0x6D3) ||
  (cp >= 0x6D5 && cp <= 0x6D5) ||
  (cp >= 0x6E5 && cp <= 0x6E6) ||
  (cp >= 0x6EE && cp <= 0x6EF) ||
  (cp >= 0x6FA && cp <= 0x6FC) ||
  (cp >= 0x6FF && cp <= 0x6FF) ||
  (cp >= 0x710 && cp <= 0x72F) ||
  (cp >= 0x74D && cp <= 0x7A5) ||
  (cp >= 0x7B1 && cp <= 0x7B1) ||
  (cp >= 0x7CA && cp <= 0x7EA) ||
  (cp >= 0x904 && cp <= 0x939) ||
  (cp >= 0x958 && cp <= 0x961) ||
  (cp >= 0x972 && cp <= 0x97F) ||
  (cp >= 0x985 && cp <= 0x9B9) ||
  (cp >= 0xA05 && cp <= 0xA39) ||
  (cp >= 0xA85 && cp <= 0xAB9) ||
  (cp >= 0xB05 && cp <= 0xB39) ||
  (cp >= 0xB85 && cp <= 0xBB9) ||
  (cp >= 0xC05 && cp <= 0xC39) ||
  (cp >= 0xC85 && cp <= 0xCB9) ||
  (cp >= 0xD05 && cp <= 0xD3A) ||
  (cp >= 0xD85 && cp <= 0xDC6) ||
  (cp >= 0xE01 && cp <= 0xE30) ||
  (cp >= 0xE32 && cp <= 0xE33) ||
  (cp >= 0xE40 && cp <= 0xE46) ||
  (cp >= 0xE81 && cp <= 0xEB0) ||
  (cp >= 0xEAD && cp <= 0xEB9) ||
  (cp >= 0xEC0 && cp <= 0xEC6) ||
  (cp >= 0xF40 && cp <= 0xF6C) ||
  (cp >= 0x1000 && cp <= 0x102A) ||
  (cp >= 0x10A0 && cp <= 0x10FA) ||
  (cp >= 0x1100 && cp <= 0x115F) ||
  (cp >= 0x1200 && cp <= 0x135A) ||
  (cp >= 0x13A0 && cp <= 0x13F5) ||
  (cp >= 0x1401 && cp <= 0x166C) ||
  (cp >= 0x1681 && cp <= 0x169A) ||
  (cp >= 0x16A0 && cp <= 0x16EA) ||
  (cp >= 0x1780 && cp <= 0x17B3) ||
  (cp >= 0x1820 && cp <= 0x1878) ||
  (cp >= 0x3041 && cp <= 0x3096) ||
  (cp >= 0x309D && cp <= 0x309F) ||
  (cp >= 0x30A1 && cp <= 0x30FA) ||
  (cp >= 0x30FC && cp <= 0x30FF) ||
  (cp >= 0x3105 && cp <= 0x312F) ||
  (cp >= 0x3131 && cp <= 0x318E) ||
  (cp >= 0x31A0 && cp <= 0x31BF) ||
  (cp >= 0x31F0 && cp <= 0x31FF) ||
  (cp >= 0x3400 && cp <= 0x4DBF) ||
  (cp >= 0x4E00 && cp <= 0x9FFF) ||
  (cp >= 0xA000 && cp <= 0xA48C) ||
  (cp >= 0xAC00 && cp <= 0xD7A3) ||
  (cp >= 0xF900 && cp <= 0xFA6D) ||
  (cp >= 0xFA70 && cp <= 0xFAD9) ||
  (cp >= 0x20000 && cp <= 0x2FA1F)
}

///|
fn unicode_class_matches(name : String, cp : Int32) -> Bool {
  let upper = is_ascii_upper_cp(cp) ||
    (cp >= 0x80 && case_map_lookup(case_lower_runs, cp) != cp)
  let lower = is_ascii_lower_cp(cp) ||
    (cp >= 0x80 && case_map_lookup(case_upper_runs, cp) != cp)
  let alpha = unicode_is_letter_cp(cp)
  let digit = unicode_digit_cp(cp)
  let cntrl = cp < 32 || cp == 0x7F || (cp >= 0x80 && cp <= 0x9F)
  let space = unicode_is_space_cp(cp)
  let printable = cp >= 32 &&
    cp <= 0x10FFFF &&
    !cntrl &&
    !(cp >= 0xD800 && cp <= 0xDFFF)
  match name {
    "alpha" => alpha
    "digit" => digit
    "alnum" => alpha || digit
    "upper" => upper
    "lower" => lower
    "space" => space
    "blank" => unicode_is_blank_cp(cp)
    "cntrl" => cntrl
    "print" => printable
    "graph" => printable && !space
    "punct" => printable && !space && !alpha && !digit
    "xdigit" => is_ascii_hex_cp(cp)
    _ => false
  }
}

// ---------------------------------------------------------------------------
// LC_COLLATE: deterministic UCA-style multi-level comparison for Latin
// scripts, with C/code-point collation for the C and C.UTF-8 profiles.

///|
priv struct CollKeys {
  prim : Array[Int32]
  sec : Array[Int32]
  tert : Array[Int32]
}

///|
fn coll_keys_rank(rank : Int32, upper : Bool) -> CollKeys {
  { prim: [rank], sec: [0], tert: [if upper { 2 } else { 1 }], }
}

///|
fn ascii_letter_index(base : Char) -> Int32 {
  base.to_int() - 97
}

///|
fn coll_latin_simple(base : Char, accent : Int32, upper : Bool) -> CollKeys {
  {
    prim: [10000 + ascii_letter_index(base) * 10],
    sec: [accent],
    tert: [if upper { 2 } else { 1 }],
  }
}

///|
fn coll_latin_expand(bases : Array[Char], upper : Bool) -> CollKeys {
  let prim : Array[Int32] = []
  let sec : Array[Int32] = []
  let tert : Array[Int32] = []
  let mut i = 0
  while i < bases.length() {
    prim.push(10000 + ascii_letter_index(bases[i]) * 10)
    sec.push(0)
    tert.push(if upper { 2 } else { 1 })
    i = i + 1
  }
  { prim, sec, tert, }
}

///|
fn latin1_coll_keys(cp : Int32) -> CollKeys? {
  match cp {
    0xAA => Some(coll_latin_simple('a', 0, false))
    0xBA => Some(coll_latin_simple('o', 0, false))
    0xC0 => Some(coll_latin_simple('a', 1, true))
    0xE0 => Some(coll_latin_simple('a', 1, false))
    0xC1 => Some(coll_latin_simple('a', 2, true))
    0xE1 => Some(coll_latin_simple('a', 2, false))
    0xC2 => Some(coll_latin_simple('a', 3, true))
    0xE2 => Some(coll_latin_simple('a', 3, false))
    0xC3 => Some(coll_latin_simple('a', 4, true))
    0xE3 => Some(coll_latin_simple('a', 4, false))
    0xC4 => Some(coll_latin_simple('a', 5, true))
    0xE4 => Some(coll_latin_simple('a', 5, false))
    0xC5 => Some(coll_latin_simple('a', 6, true))
    0xE5 => Some(coll_latin_simple('a', 6, false))
    0xC6 => Some(coll_latin_expand(['a', 'e'], true))
    0xE6 => Some(coll_latin_expand(['a', 'e'], false))
    0xC7 => Some(coll_latin_simple('c', 7, true))
    0xE7 => Some(coll_latin_simple('c', 7, false))
    0xC8 => Some(coll_latin_simple('e', 1, true))
    0xE8 => Some(coll_latin_simple('e', 1, false))
    0xC9 => Some(coll_latin_simple('e', 2, true))
    0xE9 => Some(coll_latin_simple('e', 2, false))
    0xCA => Some(coll_latin_simple('e', 3, true))
    0xEA => Some(coll_latin_simple('e', 3, false))
    0xCB => Some(coll_latin_simple('e', 5, true))
    0xEB => Some(coll_latin_simple('e', 5, false))
    0xCC => Some(coll_latin_simple('i', 1, true))
    0xEC => Some(coll_latin_simple('i', 1, false))
    0xCD => Some(coll_latin_simple('i', 2, true))
    0xED => Some(coll_latin_simple('i', 2, false))
    0xCE => Some(coll_latin_simple('i', 3, true))
    0xEE => Some(coll_latin_simple('i', 3, false))
    0xCF => Some(coll_latin_simple('i', 5, true))
    0xEF => Some(coll_latin_simple('i', 5, false))
    0xD0 => Some(coll_latin_simple('d', 8, true))
    0xF0 => Some(coll_latin_simple('d', 8, false))
    0xD1 => Some(coll_latin_simple('n', 4, true))
    0xF1 => Some(coll_latin_simple('n', 4, false))
    0xD2 => Some(coll_latin_simple('o', 1, true))
    0xF2 => Some(coll_latin_simple('o', 1, false))
    0xD3 => Some(coll_latin_simple('o', 2, true))
    0xF3 => Some(coll_latin_simple('o', 2, false))
    0xD4 => Some(coll_latin_simple('o', 3, true))
    0xF4 => Some(coll_latin_simple('o', 3, false))
    0xD5 => Some(coll_latin_simple('o', 4, true))
    0xF5 => Some(coll_latin_simple('o', 4, false))
    0xD6 => Some(coll_latin_simple('o', 5, true))
    0xF6 => Some(coll_latin_simple('o', 5, false))
    0xD8 => Some(coll_latin_simple('o', 8, true))
    0xF8 => Some(coll_latin_simple('o', 8, false))
    0xD9 => Some(coll_latin_simple('u', 1, true))
    0xF9 => Some(coll_latin_simple('u', 1, false))
    0xDA => Some(coll_latin_simple('u', 2, true))
    0xFA => Some(coll_latin_simple('u', 2, false))
    0xDB => Some(coll_latin_simple('u', 3, true))
    0xFB => Some(coll_latin_simple('u', 3, false))
    0xDC => Some(coll_latin_simple('u', 5, true))
    0xFC => Some(coll_latin_simple('u', 5, false))
    0xDD => Some(coll_latin_simple('y', 2, true))
    0xFD => Some(coll_latin_simple('y', 2, false))
    0xDE => Some(coll_latin_expand(['t', 'h'], true))
    0xFE => Some(coll_latin_expand(['t', 'h'], false))
    0xDF => Some(coll_latin_expand(['s', 's'], false))
    0xFF => Some(coll_latin_simple('y', 5, false))
    _ => None
  }
}

///|
fn latin_ext_a_coll_keys(cp : Int32) -> CollKeys? {
  match cp {
    0x100 => Some(coll_latin_simple('a', 9, true))
    0x101 => Some(coll_latin_simple('a', 9, false))
    0x102 => Some(coll_latin_simple('a', 10, true))
    0x103 => Some(coll_latin_simple('a', 10, false))
    0x104 => Some(coll_latin_simple('a', 11, true))
    0x105 => Some(coll_latin_simple('a', 11, false))
    0x106 => Some(coll_latin_simple('c', 2, true))
    0x107 => Some(coll_latin_simple('c', 2, false))
    0x108 => Some(coll_latin_simple('c', 3, true))
    0x109 => Some(coll_latin_simple('c', 3, false))
    0x10A => Some(coll_latin_simple('c', 12, true))
    0x10B => Some(coll_latin_simple('c', 12, false))
    0x10C => Some(coll_latin_simple('c', 13, true))
    0x10D => Some(coll_latin_simple('c', 13, false))
    0x10E => Some(coll_latin_simple('d', 13, true))
    0x10F => Some(coll_latin_simple('d', 13, false))
    0x110 => Some(coll_latin_simple('d', 8, true))
    0x111 => Some(coll_latin_simple('d', 8, false))
    0x112 => Some(coll_latin_simple('e', 9, true))
    0x113 => Some(coll_latin_simple('e', 9, false))
    0x114 => Some(coll_latin_simple('e', 10, true))
    0x115 => Some(coll_latin_simple('e', 10, false))
    0x116 => Some(coll_latin_simple('e', 12, true))
    0x117 => Some(coll_latin_simple('e', 12, false))
    0x118 => Some(coll_latin_simple('e', 11, true))
    0x119 => Some(coll_latin_simple('e', 11, false))
    0x11A => Some(coll_latin_simple('e', 13, true))
    0x11B => Some(coll_latin_simple('e', 13, false))
    0x11C => Some(coll_latin_simple('g', 3, true))
    0x11D => Some(coll_latin_simple('g', 3, false))
    0x11E => Some(coll_latin_simple('g', 10, true))
    0x11F => Some(coll_latin_simple('g', 10, false))
    0x120 => Some(coll_latin_simple('g', 12, true))
    0x121 => Some(coll_latin_simple('g', 12, false))
    0x122 => Some(coll_latin_simple('g', 7, true))
    0x123 => Some(coll_latin_simple('g', 7, false))
    0x124 => Some(coll_latin_simple('h', 3, true))
    0x125 => Some(coll_latin_simple('h', 3, false))
    0x126 => Some(coll_latin_simple('h', 8, true))
    0x127 => Some(coll_latin_simple('h', 8, false))
    0x128 => Some(coll_latin_simple('i', 4, true))
    0x129 => Some(coll_latin_simple('i', 4, false))
    0x12A => Some(coll_latin_simple('i', 9, true))
    0x12B => Some(coll_latin_simple('i', 9, false))
    0x12C => Some(coll_latin_simple('i', 10, true))
    0x12D => Some(coll_latin_simple('i', 10, false))
    0x12E => Some(coll_latin_simple('i', 11, true))
    0x12F => Some(coll_latin_simple('i', 11, false))
    0x130 => Some(coll_latin_simple('i', 12, true))
    0x131 => Some(coll_latin_simple('i', 0, false))
    0x132 => Some(coll_latin_expand(['i', 'j'], true))
    0x133 => Some(coll_latin_expand(['i', 'j'], false))
    0x134 => Some(coll_latin_simple('j', 3, true))
    0x135 => Some(coll_latin_simple('j', 3, false))
    0x136 => Some(coll_latin_simple('k', 7, true))
    0x137 => Some(coll_latin_simple('k', 7, false))
    0x138 => Some(coll_latin_simple('k', 0, false))
    0x139 => Some(coll_latin_simple('l', 2, true))
    0x13A => Some(coll_latin_simple('l', 2, false))
    0x13B => Some(coll_latin_simple('l', 7, true))
    0x13C => Some(coll_latin_simple('l', 7, false))
    0x13D => Some(coll_latin_simple('l', 13, true))
    0x13E => Some(coll_latin_simple('l', 13, false))
    0x13F => Some(coll_latin_simple('l', 14, true))
    0x140 => Some(coll_latin_simple('l', 14, false))
    0x141 => Some(coll_latin_simple('l', 8, true))
    0x142 => Some(coll_latin_simple('l', 8, false))
    0x143 => Some(coll_latin_simple('n', 2, true))
    0x144 => Some(coll_latin_simple('n', 2, false))
    0x145 => Some(coll_latin_simple('n', 7, true))
    0x146 => Some(coll_latin_simple('n', 7, false))
    0x147 => Some(coll_latin_simple('n', 13, true))
    0x148 => Some(coll_latin_simple('n', 13, false))
    0x149 => Some(coll_latin_simple('n', 0, false))
    0x14A => Some(coll_latin_simple('n', 0, true))
    0x14B => Some(coll_latin_simple('n', 0, false))
    0x14C => Some(coll_latin_simple('o', 9, true))
    0x14D => Some(coll_latin_simple('o', 9, false))
    0x14E => Some(coll_latin_simple('o', 10, true))
    0x14F => Some(coll_latin_simple('o', 10, false))
    0x150 => Some(coll_latin_simple('o', 15, true))
    0x151 => Some(coll_latin_simple('o', 15, false))
    0x152 => Some(coll_latin_expand(['o', 'e'], true))
    0x153 => Some(coll_latin_expand(['o', 'e'], false))
    0x154 => Some(coll_latin_simple('r', 2, true))
    0x155 => Some(coll_latin_simple('r', 2, false))
    0x156 => Some(coll_latin_simple('r', 7, true))
    0x157 => Some(coll_latin_simple('r', 7, false))
    0x158 => Some(coll_latin_simple('r', 13, true))
    0x159 => Some(coll_latin_simple('r', 13, false))
    0x15A => Some(coll_latin_simple('s', 2, true))
    0x15B => Some(coll_latin_simple('s', 2, false))
    0x15C => Some(coll_latin_simple('s', 3, true))
    0x15D => Some(coll_latin_simple('s', 3, false))
    0x15E => Some(coll_latin_simple('s', 7, true))
    0x15F => Some(coll_latin_simple('s', 7, false))
    0x160 => Some(coll_latin_simple('s', 13, true))
    0x161 => Some(coll_latin_simple('s', 13, false))
    0x162 => Some(coll_latin_simple('t', 7, true))
    0x163 => Some(coll_latin_simple('t', 7, false))
    0x164 => Some(coll_latin_simple('t', 13, true))
    0x165 => Some(coll_latin_simple('t', 13, false))
    0x166 => Some(coll_latin_simple('t', 8, true))
    0x167 => Some(coll_latin_simple('t', 8, false))
    0x168 => Some(coll_latin_simple('u', 4, true))
    0x169 => Some(coll_latin_simple('u', 4, false))
    0x16A => Some(coll_latin_simple('u', 9, true))
    0x16B => Some(coll_latin_simple('u', 9, false))
    0x16C => Some(coll_latin_simple('u', 10, true))
    0x16D => Some(coll_latin_simple('u', 10, false))
    0x16E => Some(coll_latin_simple('u', 6, true))
    0x16F => Some(coll_latin_simple('u', 6, false))
    0x170 => Some(coll_latin_simple('u', 15, true))
    0x171 => Some(coll_latin_simple('u', 15, false))
    0x172 => Some(coll_latin_simple('u', 11, true))
    0x173 => Some(coll_latin_simple('u', 11, false))
    0x174 => Some(coll_latin_simple('w', 3, true))
    0x175 => Some(coll_latin_simple('w', 3, false))
    0x176 => Some(coll_latin_simple('y', 3, true))
    0x177 => Some(coll_latin_simple('y', 3, false))
    0x178 => Some(coll_latin_simple('y', 5, true))
    0x179 => Some(coll_latin_simple('z', 2, true))
    0x17A => Some(coll_latin_simple('z', 2, false))
    0x17B => Some(coll_latin_simple('z', 12, true))
    0x17C => Some(coll_latin_simple('z', 12, false))
    0x17D => Some(coll_latin_simple('z', 13, true))
    0x17E => Some(coll_latin_simple('z', 13, false))
    0x17F => Some(coll_latin_simple('s', 0, false))
    _ => None
  }
}

///|
/// Language-specific primary weights for letters that sort as separate
/// letters after z (or, for Spanish, between n and o).
fn tailored_coll_keys(lang : String, cp : Int32) -> CollKeys? {
  match lang {
    "sv" | "fi" =>
      match cp {
        0xE5 => Some(coll_keys_rank(10260, false))
        0xC5 => Some(coll_keys_rank(10260, true))
        0xE4 => Some(coll_keys_rank(10270, false))
        0xC4 => Some(coll_keys_rank(10270, true))
        0xF6 => Some(coll_keys_rank(10280, false))
        0xD6 => Some(coll_keys_rank(10280, true))
        _ => None
      }
    "da" | "nb" | "nn" | "no" =>
      match cp {
        0xE6 => Some(coll_keys_rank(10260, false))
        0xC6 => Some(coll_keys_rank(10260, true))
        0xF8 => Some(coll_keys_rank(10270, false))
        0xD8 => Some(coll_keys_rank(10270, true))
        0xE5 => Some(coll_keys_rank(10280, false))
        0xC5 => Some(coll_keys_rank(10280, true))
        _ => None
      }
    "es" =>
      match cp {
        0xF1 => Some(coll_keys_rank(10135, false))
        0xD1 => Some(coll_keys_rank(10135, true))
        _ => None
      }
    _ => None
  }
}

///|
fn coll_keys(cp : Int32, collate : CollateKind) -> CollKeys {
  match collate {
    C => coll_keys_rank(cp, false)
    Lang(lang) => {
      match tailored_coll_keys(lang, cp) {
        Some(k) => return k
        None => ()
      }
      if cp >= 0x20 && cp <= 0x7E {
        if cp >= 97 && cp <= 122 {
          return coll_keys_rank(10000 + (cp - 97) * 10, false)
        }
        if cp >= 65 && cp <= 90 {
          return coll_keys_rank(10000 + (cp - 65) * 10, true)
        }
        if cp >= 48 && cp <= 57 {
          return coll_keys_rank(1000 + (cp - 48), false)
        }
        return coll_keys_rank(200 + cp, false)
      }
      if unicode_is_space_cp(cp) {
        return coll_keys_rank(60, false)
      }
      if cp < 0x20 || cp == 0x7F {
        return coll_keys_rank(10 + cp, false)
      }
      match latin1_coll_keys(cp) {
        Some(k) => return k
        None => ()
      }
      match latin_ext_a_coll_keys(cp) {
        Some(k) => return k
        None => ()
      }
      if unicode_is_letter_cp(cp) {
        // Case-insensitive primary via the uppercase form; case only
        // breaks ties at the tertiary level.
        let canon = case_map_lookup(case_upper_runs, cp)
        let is_lower = canon != cp
        let is_upper = !is_lower && case_map_lookup(case_lower_runs, cp) != cp
        return coll_keys_rank(40000 + canon, is_upper)
      }
      coll_keys_rank(30000 + cp, false)
    }
  }
}

///|
fn append_int32(dst : Array[Int32], src : Array[Int32]) -> Unit {
  let mut i = 0
  while i < src.length() {
    dst.push(src[i])
    i = i + 1
  }
}

///|
fn compare_int32_arrays(a : Array[Int32], b : Array[Int32]) -> Int32 {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  let mut i = 0
  while i < n {
    if a[i] < b[i] {
      return -1
    }
    if a[i] > b[i] {
      return 1
    }
    i = i + 1
  }
  if a.length() < b.length() {
    -1
  } else if a.length() > b.length() {
    1
  } else {
    0
  }
}

///|
fn build_coll_keys(s : String, collate : CollateKind) -> CollKeys {
  let prim : Array[Int32] = []
  let sec : Array[Int32] = []
  let tert : Array[Int32] = []
  let cs = s.to_array()
  let mut i = 0
  while i < cs.length() {
    let k = coll_keys(cs[i].to_int(), collate)
    append_int32(prim, k.prim)
    append_int32(sec, k.sec)
    append_int32(tert, k.tert)
    i = i + 1
  }
  { prim, sec, tert, }
}

///|
/// Locale-aware string comparison for comparison operators and sort order.
fn collate_compare(collate : CollateKind, a : String, b : String) -> Int32 {
  match collate {
    C => strcmp_lex(a, b)
    Lang(_) => {
      if a == b {
        return 0
      }
      let ka = build_coll_keys(a, collate)
      let kb = build_coll_keys(b, collate)
      let c1 = compare_int32_arrays(ka.prim, kb.prim)
      if c1 != 0 {
        return c1
      }
      let c2 = compare_int32_arrays(ka.sec, kb.sec)
      if c2 != 0 {
        return c2
      }
      let c3 = compare_int32_arrays(ka.tert, kb.tert)
      if c3 != 0 {
        return c3
      }
      strcmp_lex(a, b)
    }
  }
}

///|
fn collate_primary_compare_char(
  collate : CollateKind,
  a : Char,
  b : Char,
) -> Int32 {
  match collate {
    C => if a < b { -1 } else if a > b { 1 } else { 0 }
    Lang(_) => {
      let ka = coll_keys(a.to_int(), collate)
      let kb = coll_keys(b.to_int(), collate)
      compare_int32_arrays(ka.prim, kb.prim)
    }
  }
}

///|
/// Bracket range membership: code-point order in the C collation, primary
/// weight order otherwise.
fn char_in_collate_range(
  collate : CollateKind,
  lo : Char,
  hi : Char,
  c : Char,
) -> Bool {
  match collate {
    C => lo <= c && c <= hi
    Lang(_) =>
      collate_primary_compare_char(collate, lo, c) <= 0 &&
      collate_primary_compare_char(collate, c, hi) <= 0
  }
}

///|
/// Equivalence-class membership: identical primary weight sequences.
fn char_equiv_collate(
  collate : CollateKind,
  reference : Char,
  c : Char,
) -> Bool {
  match collate {
    C => reference == c
    Lang(_) => {
      if reference == c {
        return true
      }
      let ka = coll_keys(reference.to_int(), collate)
      let kb = coll_keys(c.to_int(), collate)
      compare_int32_arrays(ka.prim, kb.prim) == 0
    }
  }
}
