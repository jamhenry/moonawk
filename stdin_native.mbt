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

///|
#borrow(cmd)
extern "C" fn cmd_open_ffi(cmd : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_cmd_open"

///|
#borrow(buf)
extern "C" fn cmd_read_chunk_ffi(
  id : Int32,
  buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "moonawk_cmd_read"

///|
extern "C" fn cmd_close_ffi(id : Int32) -> Int32 = "moonawk_cmd_close"

///|
/// Runs `cmd` through the shell and captures its entire standard output,
/// returning the bytes and the command's exit status.
pub fn read_command_bytes(cmd : String) -> (Bytes, Int32) raise AwkError {
  let cs = cmd.to_array()
  let cmd_bytes : FixedArray[Byte] = FixedArray::make(cs.length(), 0)
  let mut ci = 0
  while ci < cs.length() {
    cmd_bytes[ci] = cs[ci].to_int().to_byte()
    ci = ci + 1
  }
  let id = cmd_open_ffi(cmd_bytes, cs.length())
  if id < 0 {
    raise AwkError("can't open pipe '\{cmd}' for reading")
  }
  let chunks : Array[FixedArray[Byte]] = []
  let sizes : Array[Int32] = []
  while true {
    let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
    let n = cmd_read_chunk_ffi(id, buf, 65536)
    if n < 0 {
      cmd_close_ffi(id) |> ignore
      raise AwkError("can't read pipe '\{cmd}'")
    }
    if n == 0 {
      break
    }
    chunks.push(buf)
    sizes.push(n)
  }
  let status = cmd_close_ffi(id)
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
  (Bytes::from_array(out), status)
}

///|
#borrow(buf)
extern "C" fn write_stdout_ffi(buf : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_write_stdout"

///|
/// Writes the interpreter's output bytes to stdout; false on a C write
/// error (closed pipe).
pub fn write_stdout_text(text : String) -> Bool {
  let bytes = string_to_bytes(text)
  let n = bytes.length()
  if n == 0 {
    return true
  }
  let buf : FixedArray[Byte] = FixedArray::make(n, 0)
  let mut i = 0
  while i < n {
    buf[i] = bytes[i]
    i = i + 1
  }
  write_stdout_ffi(buf, n) == 0
}
