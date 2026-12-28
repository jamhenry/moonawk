///|
#borrow(buf)
extern "C" fn read_stdin_chunk_ffi(
  buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "moonawk_read_stdin"

///|
#borrow(path)
extern "C" fn open_read_ffi(path : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_open_read"

///|
#borrow(buf)
extern "C" fn read_fd_ffi(
  fd : Int32,
  buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "moonawk_read_fd"

///|
extern "C" fn close_fd_ffi(fd : Int32) -> Int32 = "moonawk_close_fd"

///|
fn bytes_prefix(buf : FixedArray[Byte], n : Int32) -> Bytes {
  let out : Array[Byte] = []
  let mut i = 0
  while i < n {
    out.push(buf[i])
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
fn path_fixed_array(name : String) -> FixedArray[Byte] {
  let bytes = string_to_bytes(name)
  let n = bytes.length()
  let out : FixedArray[Byte] = FixedArray::make(n, 0)
  let mut i = 0
  while i < n {
    out[i] = bytes[i]
    i = i + 1
  }
  out
}

///|
/// Reads up to 64 KiB from fd 0 sequentially; empty Bytes means EOF.
fn read_stdin_chunk() -> Bytes raise AwkError {
  let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
  let n = read_stdin_chunk_ffi(buf, 65536)
  if n < 0 {
    raise AwkError("can't read standard input")
  }
  bytes_prefix(buf, n)
}

///|
/// Opens a file for sequential reading; -1 when missing, unreadable, or a directory.
fn open_input_file(name : String) -> Int32 {
  let p = path_fixed_array(name)
  open_read_ffi(p, p.length())
}

///|
/// Reads the next chunk from an open input handle; empty Bytes means EOF.
fn read_input_chunk(handle : Int32, name : String) -> Bytes raise AwkError {
  if handle < 0 {
    raise AwkError("can't read file '\{name}'")
  }
  let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
  let n = read_fd_ffi(handle, buf, 65536)
  if n < 0 {
    raise AwkError("can't read file '\{name}'")
  }
  bytes_prefix(buf, n)
}

///|
fn close_input_file(handle : Int32) -> Bool {
  handle >= 0 && close_fd_ffi(handle) == 0
}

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
#borrow(cmd)
extern "C" fn cmd_open_ffi(cmd : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_cmd_open"

///|
#borrow(cmd)
extern "C" fn cmd_open_w_ffi(cmd : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_cmd_open_w"

///|
#borrow(buf)
extern "C" fn cmd_write_ffi(
  id : Int32,
  buf : FixedArray[Byte],
  len : Int32,
) -> Int32 = "moonawk_cmd_write"

///|
extern "C" fn cmd_close_w_ffi(id : Int32) -> Int32 = "moonawk_cmd_close_w"

///|
#borrow(cmd)
extern "C" fn system_ffi(cmd : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_system"

///|
#borrow(buf)
extern "C" fn write_stderr_ffi(buf : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_write_stderr"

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
fn string_to_byte_array(s : String, locale : Locale) -> FixedArray[Byte] {
  let bytes = locale.encode(s)
  let n = bytes.length()
  let out : FixedArray[Byte] = FixedArray::make(n, 0)
  let mut i = 0
  while i < n {
    out[i] = bytes[i]
    i = i + 1
  }
  out
}

///|
/// Runs `cmd` through the shell and captures its entire standard output,
/// returning the bytes and the command's exit status.
pub fn read_command_bytes(
  cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> (Bytes, Int32) raise AwkError {
  let cmd_bytes = string_to_byte_array(cmd, locale)
  let id = cmd_open_ffi(cmd_bytes, cmd_bytes.length())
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
/// Opens `cmd` through the shell for streaming `cmd | getline` reads.
fn open_command_reader(
  cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let cmd_bytes = string_to_byte_array(cmd, locale)
  let id = cmd_open_ffi(cmd_bytes, cmd_bytes.length())
  if id < 0 {
    raise AwkError("can't open pipe '\{cmd}' for reading")
  }
  id
}

///|
/// Reads the next available bytes from a command reader; empty at EOF.
fn read_command_chunk(id : Int32, cmd : String) -> Bytes raise AwkError {
  let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
  let n = cmd_read_chunk_ffi(id, buf, 65536)
  if n < 0 {
    raise AwkError("can't read pipe '\{cmd}'")
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < n {
    out.push(buf[i])
    i = i + 1
  }
  Bytes::from_array(out)
}

///|
/// Closes a command reader and waits for the command; -1 when pclose fails.
fn close_command_reader(id : Int32) -> Int32 {
  cmd_close_ffi(id)
}

///|
/// Starts `cmd` through the shell in write mode for `print | cmd`.
pub fn open_command_writer(
  cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let cmd_bytes = string_to_byte_array(cmd, locale)
  let id = cmd_open_w_ffi(cmd_bytes, cmd_bytes.length())
  if id < 0 {
    raise AwkError("can't open pipe '\{cmd}' for writing")
  }
  id
}

///|
/// Writes and flushes one batch of output to a `print | cmd` pipe.
pub fn write_command_writer(
  id : Int32,
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  let text_bytes = string_to_byte_array(text, locale)
  cmd_write_ffi(id, text_bytes, text_bytes.length()) == 0
}

///|
/// Closes a write-mode pipe, waiting for the command; -1 when pclose fails.
pub fn close_command_writer(id : Int32) -> Int32 {
  cmd_close_w_ffi(id)
}

///|
/// Runs `cmd` through the shell and reports the AWK-level status; -1 when
/// system(3) itself fails.
pub fn run_system_command(
  cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 {
  let cmd_bytes = string_to_byte_array(cmd, locale)
  system_ffi(cmd_bytes, cmd_bytes.length())
}

///|
/// Writes bytes to standard error for `print > "/dev/stderr"`.
pub fn write_stderr_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  let text_bytes = string_to_byte_array(text, locale)
  write_stderr_ffi(text_bytes, text_bytes.length()) == 0
}

///|
#borrow(buf)
extern "C" fn write_stdout_ffi(buf : FixedArray[Byte], len : Int32) -> Int32 = "moonawk_write_stdout"

///|
/// Writes the interpreter's output bytes to stdout; false on a C write
/// error (closed pipe).
pub fn write_stdout_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  let bytes = locale.encode(text)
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
