///|
test "version is not empty" {
  inspect(@moonawk.version().length() > 0, content="true")
}
