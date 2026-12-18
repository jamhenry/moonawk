///|
/// Node's process.argv is [node, script, ...args]. Treat the script path as
/// argv[0], like the executable path on native and wasm targets.
fn cli_args() -> Array[String] {
  let raw = @env.args()
  let out : Array[String] = []
  if raw.length() == 0 {
    return out
  }
  let mut start = 1
  if raw.length() >= 2 {
    out.push(raw[1])
    start = 2
  } else {
    out.push(raw[0])
  }
  let mut i = start
  while i < raw.length() {
    out.push(raw[i])
    i = i + 1
  }
  out
}

///|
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
