///|
#external
priv type XExternByteArray

///|
#external
priv type XByteArrayReadHandle

///|
fn read_stdin_ffi() -> XExternByteArray = "__moonbit_io_unstable" "read_bytes_from_stdin"

///|
fn begin_read_byte_array_ffi(s : XExternByteArray) -> XByteArrayReadHandle = "__moonbit_fs_unstable" "begin_read_byte_array"

///|
fn byte_array_read_byte_ffi(h : XByteArrayReadHandle) -> Int32 = "__moonbit_fs_unstable" "byte_array_read_byte"

///|
fn finish_read_byte_array_ffi(h : XByteArrayReadHandle) = "__moonbit_fs_unstable" "finish_read_byte_array"

///|
#warnings("-unused_error_type")
pub fn read_stdin_bytes() -> Bytes raise AwkError {
  let extern_bytes = read_stdin_ffi()
  let handle = begin_read_byte_array_ffi(extern_bytes)
  let out : Array[Byte] = []
  while true {
    let b = byte_array_read_byte_ffi(handle)
    if b == -1 {
      break
    }
    out.push(b.to_byte())
  }
  finish_read_byte_array_ffi(handle)
  Bytes::from_array(out)
}

///|
priv struct WasmFileBuf {
  data : Bytes
  mut offset : Int32
}

///|
let wasm_input_files : Array[WasmFileBuf?] = []

///|
priv struct WasmStdinState {
  mut data : Bytes
  mut offset : Int32
  mut loaded : Bool
}

///|
let wasm_stdin_state : WasmStdinState = {
  data: Bytes::from_array([]),
  offset: 0,
  loaded: false,
}

///|
/// Wasm stdio fallback: caches stdin once and serves 64 KiB slices.
fn read_stdin_chunk() -> Bytes raise AwkError {
  if !wasm_stdin_state.loaded {
    wasm_stdin_state.data = read_stdin_bytes()
    wasm_stdin_state.offset = 0
    wasm_stdin_state.loaded = true
  }
  let total = wasm_stdin_state.data.length()
  let start = wasm_stdin_state.offset
  if start >= total {
    return Bytes::from_array([])
  }
  let mut end = start + 65536
  if end > total {
    end = total
  }
  let out : Array[Byte] = []
  let mut i = start
  while i < end {
    out.push(wasm_stdin_state.data[i])
    i = i + 1
  }
  wasm_stdin_state.offset = end
  Bytes::from_array(out)
}

///|
/// wasm-gc has no incremental file handles in x/fs, so wasm targets load the
/// file bytes once per open handle and serve sequential 64 KiB chunks.
fn open_input_file(name : String) -> Int32 {
  let is_dir = @fs.is_dir(name) catch { _ => true }
  if is_dir {
    return -1
  }
  let data = @fs.read_file_to_bytes(name) catch { _ => return -1 }
  let entry : WasmFileBuf = { data, offset: 0, }
  let mut i = 0
  while i < wasm_input_files.length() {
    if wasm_input_files[i] is None {
      wasm_input_files[i] = Some(entry)
      return i
    }
    i = i + 1
  }
  wasm_input_files.push(Some(entry))
  wasm_input_files.length() - 1
}

///|
fn read_input_chunk(handle : Int32, name : String) -> Bytes raise AwkError {
  if handle < 0 || handle >= wasm_input_files.length() {
    raise AwkError("can't read file '\{name}'")
  }
  match wasm_input_files[handle] {
    None => raise AwkError("can't read file '\{name}'")
    Some(entry) => {
      let total = entry.data.length()
      let start = entry.offset
      if start >= total {
        return Bytes::from_array([])
      }
      let mut end = start + 65536
      if end > total {
        end = total
      }
      let out : Array[Byte] = []
      let mut i = start
      while i < end {
        out.push(entry.data[i])
        i = i + 1
      }
      entry.offset = end
      Bytes::from_array(out)
    }
  }
}

///|
fn close_input_file(handle : Int32) -> Bool {
  if handle < 0 || handle >= wasm_input_files.length() {
    return false
  }
  match wasm_input_files[handle] {
    None => false
    Some(_) => {
      wasm_input_files[handle] = None
      true
    }
  }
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
/// Writes to standard error; hosts without /dev/stderr fall back to eprintln.
pub fn write_stderr_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  @fs.write_bytes_to_file("/dev/stderr", locale.encode(text)) catch {
    @fs.IOError(_) => {
      let n = text.length()
      if n > 0 && text.code_unit_at(n - 1) == '\n' {
        eprintln(text[:n - 1].to_owned())
      } else {
        eprintln(text)
      }
    }
  }
  true
}

///|
/// Writes the interpreter's output; hosts without /dev/stdout fall back to
/// the print builtin. Write errors are not observable on this target.
pub fn write_stdout_text(
  text : String,
  locale~ : Locale = Locale::c_utf8(),
) -> Bool {
  if text.length() == 0 {
    return true
  }
  @fs.write_bytes_to_file("/dev/stdout", locale.encode(text)) catch {
    @fs.IOError(_) => {
      let n = text.length()
      if n > 0 && text.code_unit_at(n - 1) == '\n' {
        println(text[:n - 1].to_owned())
      } else {
        println(text)
      }
    }
  }
  true
}
