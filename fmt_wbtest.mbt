///|
fn fargs(xs : Array[Value]) -> String {
  format_values("", xs, "%.6g")
}

///|
test "printf integer conversions" {
  inspect(format_values("%d", [VNum(42.9)], "%.6g"), content="42")
  inspect(format_values("%d", [VNum(-42.9)], "%.6g"), content="-42")
  inspect(format_values("%05d", [VNum(-42.0)], "%.6g"), content="-0042")
  inspect(format_values("%+d", [VNum(7.0)], "%.6g"), content="+7")
  inspect(format_values("% d", [VNum(7.0)], "%.6g"), content=" 7")
  inspect(format_values("%.5d", [VNum(42.0)], "%.6g"), content="00042")
  inspect(format_values("%.0d", [VNum(0.0)], "%.6g"), content="")
  inspect(format_values("%x", [VNum(255.0)], "%.6g"), content="ff")
  inspect(format_values("%X", [VNum(255.0)], "%.6g"), content="FF")
  inspect(format_values("%#x", [VNum(255.0)], "%.6g"), content="0xff")
  inspect(format_values("%o", [VNum(8.0)], "%.6g"), content="10")
  inspect(format_values("%#o", [VNum(8.0)], "%.6g"), content="010")
  inspect(
    format_values("%u", [VNum(-1.0)], "%.6g"),
    content="18446744073709551615",
  )
}

///|
test "printf star width and length modifiers" {
  inspect(format_values("%*s", [VNum(3.0), VStr("x")], "%.6g"), content="  x")
  inspect(
    format_values("%-*s|", [VNum(3.0), VStr("x")], "%.6g"),
    content="x  |",
  )
  inspect(
    format_values("%*.*s", [VNum(2.0), VNum(1.0), VStr("hello")], "%.6g"),
    content=" h",
  )
  inspect(
    format_values("%-*.*s|", [VNum(3.0), VNum(1.0), VStr("hello")], "%.6g"),
    content="h  |",
  )
  inspect(format_values("%*s", [VNum(-3.0), VStr("x")], "%.6g"), content="x  ")
  inspect(
    format_values("%*.*s", [VNum(5.0), VNum(-1.0), VStr("hello")], "%.6g"),
    content="hello",
  )
  inspect(
    format_values(
      "%ld %lld %zd %jd %hd %hhd",
      [
        VNum(10000.0),
        VNum(10000.0),
        VNum(10000.0),
        VNum(10000.0),
        VNum(10000.0),
        VNum(10000.0),
      ],
      "%.6g",
    ),
    content="10000 10000 10000 10000 10000 10000",
  )
  inspect(
    format_values(
      "%lx %llx %zx %jx %hx %hhx",
      [VNum(16.0), VNum(16.0), VNum(16.0), VNum(16.0), VNum(16.0), VNum(16.0)],
      "%.6g",
    ),
    content="10 10 10 10 10 10",
  )
}

///|
test "printf floats" {
  inspect(format_values("%f", [VNum(3.14159265)], "%.6g"), content="3.141593")
  inspect(format_values("%.2f", [VNum(3.14159265)], "%.6g"), content="3.14")
  inspect(
    format_values("%10.2f", [VNum(3.14159265)], "%.6g"),
    content="      3.14",
  )
  inspect(
    format_values("%-10.2f|", [VNum(3.14159265)], "%.6g"),
    content="3.14      |",
  )
  inspect(
    format_values("%e", [VNum(12345.678)], "%.6g"),
    content="1.234568e+04",
  )
  inspect(format_values("%.2e", [VNum(12345.678)], "%.6g"), content="1.23e+04")
  inspect(format_values("%E", [VNum(0.000123)], "%.6g"), content="1.230000E-04")
  inspect(format_values("%g", [VNum(1000000.0)], "%.6g"), content="1e+06")
  inspect(format_values("%g", [VNum(0.0001)], "%.6g"), content="0.0001")
  inspect(format_values("%g", [VNum(0.00001)], "%.6g"), content="1e-05")
  inspect(format_values("%.3g", [VNum(999.9)], "%.6g"), content="1e+03")
  inspect(format_values("%.3g", [VNum(999.4)], "%.6g"), content="999")
  inspect(format_values("%.3g", [VNum(0.0001234)], "%.6g"), content="0.000123")
  inspect(format_values("%#.3g", [VNum(1.0)], "%.6g"), content="1.00")
  inspect(format_values("%.0f", [VNum(2.5)], "%.6g"), content="2")
  inspect(format_values("%.0f", [VNum(3.5)], "%.6g"), content="4")
  inspect(format_values("%f", [VNum(-0.5)], "%.6g"), content="-0.500000")
  inspect(format_values("%8.1e", [VNum(0.0)], "%.6g"), content=" 0.0e+00")
}

///|
test "printf strings and chars" {
  inspect(format_values("%s", [VStr("hi")], "%.6g"), content="hi")
  inspect(format_values("%10s", [VStr("hi")], "%.6g"), content="        hi")
  inspect(format_values("%-5d|", [VNum(3.0)], "%.6g"), content="3    |")
  inspect(format_values("%.2s", [VStr("hello")], "%.6g"), content="he")
  inspect(format_values("%c", [VNum(65.0)], "%.6g"), content="A")
  inspect(format_values("%c", [VStr("hello")], "%.6g"), content="h")
  inspect(format_values("%s|%d", [VStr("a"), VNum(1.0)], "%.6g"), content="a|1")
  inspect(format_values("100%%", [], "%.6g"), content="100%")
  inspect(format_values("%s", [VNum(3.14)], "%.2f"), content="3.14")
}

///|
test "printf argument reuse and missing" {
  inspect(format_values("%d %d", [VNum(1.0)], "%.6g"), content="1 0")
  inspect(fargs([]), content="")
}

///|
test "printf hex floats" {
  inspect(format_values("%a", [VNum(42.0)], "%.6g"), content="0x1.5p+5")
  inspect(format_values("%a", [VNum(0.5)], "%.6g"), content="0x1p-1")
  inspect(format_values("%a", [VNum(-4.0)], "%.6g"), content="-0x1p+2")
  inspect(format_values("%A", [VNum(42.0)], "%.6g"), content="0X1.5P+5")
  inspect(format_values("%.2a", [VNum(1.0)], "%.6g"), content="0x1.00p+0")
  inspect(format_values("%a", [VNum(0.0)], "%.6g"), content="0x0p+0")
}
