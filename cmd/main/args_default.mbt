///|
fn cli_args() -> Array[String] {
  @env.args()
}

///|
#cfg(all(target="native", not(platform="windows")))
extern "C" fn raw_cli_args_ffi() -> FixedArray[Bytes] = "moonbit_rt_get_cli_args"

///|
#cfg(all(target="native", not(platform="windows")))
fn cli_arg_bytes() -> Array[Bytes] {
  let raw = raw_cli_args_ffi()
  let out : Array[Bytes] = []
  let mut i = 0
  while i < raw.length() {
    out.push(raw[i])
    i = i + 1
  }
  out
}

///|
#cfg(not(all(target="native", not(platform="windows"))))
fn cli_arg_bytes() -> Array[Bytes] {
  let args = cli_args()
  let out : Array[Bytes] = []
  let mut i = 0
  while i < args.length() {
    out.push(@lib.string_to_bytes(args[i]))
    i = i + 1
  }
  out
}
