///|
/// Maps each byte to one character (Latin-1 style), so strings inside the
/// interpreter are byte-transparent no matter what the host encoding is.
pub fn bytes_to_string(bytes : Bytes) -> String {
  let n = bytes.length()
  let sb = StringBuilder()
  let mut i = 0
  while i < n {
    sb.write_char(bytes[i].to_int().unsafe_to_char())
    i = i + 1
  }
  sb.to_string()
}

///|
/// Inverse of `bytes_to_string`: each character contributes its low byte.
pub fn string_to_bytes(s : String) -> Bytes {
  let cs = s.to_array()
  let bs : Array[Byte] = []
  let mut i = 0
  while i < cs.length() {
    bs.push(cs[i].to_int().to_byte())
    i = i + 1
  }
  Bytes::from_array(bs)
}
