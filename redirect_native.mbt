///|
priv struct RedirectHandle {
  file : @fs.File
}

///|
fn redirect_handles_supported() -> Bool {
  true
}

///|
/// Opens a redirected output file: `>` truncates on first open, `>>` appends.
fn redirect_open(name : String, append : Bool) -> RedirectHandle raise AwkError {
  let file = if append {
    @fs.open(
      name,
      mode=@fs.WriteOnly,
      create_mode=@fs.OpenOrCreate,
      append=true,
    ) catch {
      _ => raise AwkError("can't write file '\{name}'")
    }
  } else {
    @fs.open(name, mode=@fs.WriteOnly, create_mode=@fs.CreateOrTruncate) catch {
      _ => raise AwkError("can't write file '\{name}'")
    }
  }
  { file, }
}

///|
fn redirect_write(handle : RedirectHandle, bytes : Bytes) -> Bool {
  handle.file.write(bytes) catch {
    _ => return false
  }
  true
}

///|
fn redirect_close(handle : RedirectHandle) -> Unit {
  handle.file.close()
}
