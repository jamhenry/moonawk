///|
/// Redirected files stay on the whole-content re-sync path on wasm and
/// wasm-gc targets without incremental file handles.
type RedirectHandle = Unit

///|
fn redirect_handles_supported() -> Bool {
  false
}

///|
fn redirect_open(
  _name : String,
  _append : Bool,
) -> RedirectHandle raise AwkError {
  raise AwkError("can't write file '\{_name}'")
}

///|
fn redirect_write(_handle : RedirectHandle, _bytes : Bytes) -> Bool {
  false
}

///|
fn redirect_close(_handle : RedirectHandle) -> Unit {
  ()
}
