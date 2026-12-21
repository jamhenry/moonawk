///|
/// Decodes UTF-8 input bytes into a MoonBit string. Valid sequences become
/// their code points; each ill-formed byte becomes an unpaired low surrogate
/// in U+DC80..U+DCFF, which `string_to_bytes` maps back to the same byte.
pub fn bytes_to_string(bytes : Bytes) -> String {
  let n = bytes.length()
  let sb = StringBuilder()
  let mut i = 0
  while i < n {
    let b0 = bytes[i].to_int()
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i = i + 1
      continue
    }
    let mut len = 0
    let mut code = 0
    if b0 >= 0xC2 && b0 <= 0xDF && i + 1 < n {
      let b1 = bytes[i + 1].to_int()
      if (b1 & 0xC0) == 0x80 {
        len = 2
        code = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      }
    } else if b0 >= 0xE0 && b0 <= 0xEF && i + 2 < n {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
        if cp >= 0x800 && !(cp >= 0xD800 && cp <= 0xDFFF) {
          len = 3
          code = cp
        }
      }
    } else if b0 >= 0xF0 && b0 <= 0xF4 && i + 3 < n {
      let b1 = bytes[i + 1].to_int()
      let b2 = bytes[i + 2].to_int()
      let b3 = bytes[i + 3].to_int()
      if (b1 & 0xC0) == 0x80 && (b2 & 0xC0) == 0x80 && (b3 & 0xC0) == 0x80 {
        let cp = ((b0 & 0x07) << 18) |
          ((b1 & 0x3F) << 12) |
          ((b2 & 0x3F) << 6) |
          (b3 & 0x3F)
        if cp >= 0x10000 && cp <= 0x10FFFF {
          len = 4
          code = cp
        }
      }
    }
    if len == 0 {
      sb.write_char((0xDC00 + b0).unsafe_to_char())
      i = i + 1
    } else {
      sb.write_char(code.unsafe_to_char())
      i = i + len
    }
  }
  sb.to_string()
}

///|
/// Length of the longest prefix of `bytes` that ends on a complete UTF-8
/// character. A trailing partial sequence is left for the next chunk.
fn utf8_complete_len(bytes : Bytes) -> Int32 {
  let n = bytes.length()
  if n == 0 {
    return 0
  }
  let mut i = n - 1
  let mut back = 0
  while i >= 0 && back < 3 && (bytes[i].to_int() & 0xC0) == 0x80 {
    i = i - 1
    back = back + 1
  }
  if i < 0 {
    return n
  }
  let b = bytes[i].to_int()
  let need = if b >= 0xC2 && b <= 0xDF {
    2
  } else if b >= 0xE0 && b <= 0xEF {
    3
  } else if b >= 0xF0 && b <= 0xF4 {
    4
  } else {
    0
  }
  if need == 0 {
    return n
  }
  if n - i < need {
    return i
  }
  n
}

///|
/// Appends the UTF-8 encoding of a code point, mapping the surrogate
/// escapes produced by `bytes_to_string` back to their raw byte.
fn push_utf8_bytes(bs : Array[Byte], cp : Int32) -> Unit {
  if cp < 0x80 {
    bs.push(cp.to_byte())
  } else if cp >= 0xDC80 && cp <= 0xDCFF {
    bs.push((cp - 0xDC00).to_byte())
  } else if cp <= 0x7FF {
    bs.push((0xC0 | (cp >> 6)).to_byte())
    bs.push((0x80 | (cp & 0x3F)).to_byte())
  } else if cp <= 0xFFFF {
    bs.push((0xE0 | (cp >> 12)).to_byte())
    bs.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
    bs.push((0x80 | (cp & 0x3F)).to_byte())
  } else {
    bs.push((0xF0 | (cp >> 18)).to_byte())
    bs.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
    bs.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
    bs.push((0x80 | (cp & 0x3F)).to_byte())
  }
}

///|
/// Mirrors onetrueawk's runetochar(): values past U+10FFFF are replaced by
/// Runeerror (128) before the three-byte branch, yielding an overlong
/// sequence that decodes as three ill-formed bytes.
fn push_runetochar(bs : Array[Byte], cp : Int32) -> Unit {
  let mut c = cp
  if c < 0 {
    c = 0x80
  }
  if c <= 0x7F {
    bs.push(c.to_byte())
  } else if c <= 0x7FF {
    bs.push((0xC0 | (c >> 6)).to_byte())
    bs.push((0x80 | (c & 0x3F)).to_byte())
  } else {
    if c > 0x10FFFF {
      c = 0x80
    }
    if c <= 0xFFFF {
      bs.push((0xE0 | (c >> 12)).to_byte())
      bs.push((0x80 | ((c >> 6) & 0x3F)).to_byte())
      bs.push((0x80 | (c & 0x3F)).to_byte())
    } else {
      bs.push((0xF0 | (c >> 18)).to_byte())
      bs.push((0x80 | ((c >> 12) & 0x3F)).to_byte())
      bs.push((0x80 | ((c >> 6) & 0x3F)).to_byte())
      bs.push((0x80 | (c & 0x3F)).to_byte())
    }
  }
}

///|
/// Inverse of `bytes_to_string`: encodes strings as UTF-8, turning the
/// surrogate-escaped bytes from `bytes_to_string` back into raw bytes.
pub fn string_to_bytes(s : String) -> Bytes {
  let cs = s.to_array()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < cs.length() {
    push_utf8_bytes(bs, cs[i].to_int())
    i = i + 1
  }
  Bytes::from_array(bs)
}
