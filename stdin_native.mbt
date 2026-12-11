///|
#borrow(buf)
extern "C" fn read_stdin_chunk_ffi(
  buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "moonawk_read_stdin"

///|
pub fn read_stdin_bytes() -> Bytes raise AwkError {
  let chunks : Array[FixedArray[Byte]] = []
  let sizes : Array[Int32] = []
  while true {
    let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
    let n = read_stdin_chunk_ffi(buf, 65536)
    if n < 0 {
      raise AwkError("can't read standard input")
    }
    if n == 0 {
      break
    }
    chunks.push(buf)
    sizes.push(n)
  }
  let out : Array[Byte] = []
  let mut k = 0
  while k < chunks.length() {
    let chunk = chunks[k]
    let size = sizes[k]
    let mut i = 0
    while i < size {
      out.push(chunk[i])
      i = i + 1
    }
    k = k + 1
  }
  Bytes::from_array(out)
}

///|
fn read_stdin_raw() -> String raise AwkError {
  bytes_to_string(read_stdin_bytes())
}
