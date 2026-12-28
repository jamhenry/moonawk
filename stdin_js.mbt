///|
#module("node:fs")
extern "js" fn node_fs_read_sync(
  fd : Int32,
  buffer : FixedArray[Byte],
  offset : Int32,
  len : Int32,
  position : JsNullPosition,
) -> Int32 = "readSync"

///|
#module("node:fs")
extern "js" fn node_fs_write_sync(
  fd : Int32,
  buffer : Bytes,
  offset : Int32,
  len : Int32,
  position : JsNullPosition,
) -> Int32 = "writeSync"

///|
// Always pass null position so pipes and terminals use stream offsets.
#external
priv type JsNullPosition

///|
#external
priv type JsFdIoResult

///|
extern "js" fn js_read_fd(
  read : (Int32, FixedArray[Byte], Int32, Int32, JsNullPosition) -> Int32,
  fd : Int32,
  buffer : FixedArray[Byte],
  len : Int32,
) -> JsFdIoResult =
  #| (read, fd, buffer, len) => {
  #|   try { return { ok: true, value: read(fd, buffer, 0, len, null) }; }
  #|   catch (error) { return { ok: false, error: String((error && error.message) || error) }; }
  #| }

///|
extern "js" fn js_write_fd(
  write : (Int32, Bytes, Int32, Int32, JsNullPosition) -> Int32,
  fd : Int32,
  buffer : Bytes,
  offset : Int32,
  len : Int32,
) -> JsFdIoResult =
  #| (write, fd, buffer, offset, len) => {
  #|   try { return { ok: true, value: write(fd, buffer, offset, len, null) }; }
  #|   catch (error) { return { ok: false, error: String((error && error.message) || error) }; }
  #| }

///|
extern "js" fn JsFdIoResult::is_ok(self : JsFdIoResult) -> Bool =
  #| result => result.ok

///|
extern "js" fn JsFdIoResult::count(self : JsFdIoResult) -> Int32 =
  #| result => result.value

///|
extern "js" fn JsFdIoResult::message(self : JsFdIoResult) -> String =
  #| result => result.error

///|
#external
priv type JsFStatResult

///|
#module("node:fs")
extern "js" fn node_fs_open_sync(path : String, flags : String) -> Int32 = "openSync"

///|
#module("node:fs")
extern "js" fn node_fs_fstat_sync(fd : Int32) -> JsFStatResult = "fstatSync"

///|
#module("node:fs")
extern "js" fn node_fs_close_sync(fd : Int32) -> Unit = "closeSync"

///|
extern "js" fn js_open_input_fd(
  open_fn : (String, String) -> Int32,
  fstat_fn : (Int32) -> JsFStatResult,
  close_fn : (Int32) -> Unit,
  path : String,
) -> Int32 =
  #| (openFn, fstatFn, closeFn, path) => {
  #|   try {
  #|     const fd = openFn(path, "r");
  #|     try {
  #|       if (fstatFn(fd).isDirectory()) { closeFn(fd); return -1; }
  #|     } catch (ignored) {}
  #|     return fd;
  #|   } catch (error) { return -1; }
  #| }

///|
extern "js" fn js_close_input_fd(
  close_fn : (Int32) -> Unit,
  fd : Int32,
) -> Bool =
  #| (closeFn, fd) => {
  #|   try { closeFn(fd); return true; }
  #|   catch (error) { return false; }
  #| }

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
/// Reads up to 64 KiB from fd 0 via Node fs; empty Bytes means EOF.
fn read_stdin_chunk() -> Bytes raise AwkError {
  let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
  let res = js_read_fd(node_fs_read_sync, 0, buf, 65536)
  if !res.is_ok() {
    raise AwkError("can't read standard input: \{res.message()}")
  }
  bytes_prefix(buf, res.count())
}

///|
/// Opens a file with sequential offset reads (position = null); -1 on failure or directory.
fn open_input_file(name : String) -> Int32 {
  js_open_input_fd(
    node_fs_open_sync, node_fs_fstat_sync, node_fs_close_sync, name,
  )
}

///|
fn read_input_chunk(handle : Int32, name : String) -> Bytes raise AwkError {
  if handle < 0 {
    raise AwkError("can't read file '\{name}'")
  }
  let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
  let res = js_read_fd(node_fs_read_sync, handle, buf, 65536)
  if !res.is_ok() {
    raise AwkError("can't read file '\{name}': \{res.message()}")
  }
  bytes_prefix(buf, res.count())
}

///|
fn close_input_file(handle : Int32) -> Bool {
  handle >= 0 && js_close_input_fd(node_fs_close_sync, handle)
}

///|
fn write_fd_all(fd : Int32, bytes : Bytes) -> Bool {
  let n = bytes.length()
  if n == 0 {
    return true
  }
  let mut off = 0
  while off < n {
    let res = js_write_fd(node_fs_write_sync, fd, bytes, off, n - off)
    if !res.is_ok() || res.count() <= 0 {
      return false
    }
    off = off + res.count()
  }
  true
}

///|
/// Reads standard input directly from file descriptor 0 via Node fs.
pub fn read_stdin_bytes() -> Bytes raise AwkError {
  let chunks : Array[FixedArray[Byte]] = []
  let sizes : Array[Int32] = []
  while true {
    let buf : FixedArray[Byte] = FixedArray::make(65536, 0)
    let res = js_read_fd(node_fs_read_sync, 0, buf, 65536)
    if !res.is_ok() {
      raise AwkError("can't read standard input: \{res.message()}")
    }
    let n = res.count()
    if n <= 0 {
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
pub fn read_command_bytes(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> (Bytes, Int32) raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
fn open_command_reader(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
fn read_command_chunk(_id : Int32, _cmd : String) -> Bytes raise AwkError {
  raise AwkError("command pipes are not supported on this target")
}

///|
fn close_command_reader(_id : Int32) -> Int32 {
  -1
}

///|
pub fn open_command_writer(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 raise AwkError {
  let _ = locale
  raise AwkError("command pipes are not supported on this target")
}

///|
pub fn write_command_writer(
  _id : Int32,
  _text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  let _ = locale
  false
}

///|
pub fn close_command_writer(_id : Int32) -> Int32 {
  -1
}

///|
/// This target cannot spawn processes, so system(3) "fails" like on a host
/// without a shell: AWK sees -1.
pub fn run_system_command(
  _cmd : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Int32 {
  let _ = locale
  -1
}

///|
/// Writes raw locale-encoded bytes to file descriptor 2 without reopening
/// or truncating /dev/stderr.
pub fn write_stderr_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  write_fd_all(2, locale.encode(text))
}

///|
/// Writes raw locale-encoded bytes to file descriptor 1; returns false on
/// write error (e.g. closed pipe).
pub fn write_stdout_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  write_fd_all(1, locale.encode(text))
}
