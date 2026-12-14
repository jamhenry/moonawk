///|
test "looks_numeric grammar" {
  inspect(looks_numeric("10"), content="true")
  inspect(looks_numeric(" 10 "), content="true")
  inspect(looks_numeric("3.5e2"), content="true")
  inspect(looks_numeric(".5"), content="true")
  inspect(looks_numeric("5."), content="true")
  inspect(looks_numeric("-0.25E-3"), content="true")
  inspect(looks_numeric("1e"), content="false")
  inspect(looks_numeric(""), content="false")
  inspect(looks_numeric("abc"), content="false")
  inspect(looks_numeric("0x10"), content="false")
  inspect(looks_numeric("1 2"), content="false")
  inspect(looks_numeric("2e100"), content="true")
  inspect(looks_numeric("2e1000"), content="false")
  inspect(looks_numeric("-2e1000"), content="false")
}

///|
test "parse numeric prefix" {
  inspect(parse_num_prefix("2.5") == 2.5, content="true")
  inspect(parse_num_prefix("  -2.5e1xyz") == -25.0, content="true")
  inspect(parse_num_prefix("abc") == 0.0, content="true")
  inspect(parse_num_prefix("1e3") == 1000.0, content="true")
  inspect(parse_num_prefix("+.5") == 0.5, content="true")
  inspect(parse_num_prefix("7") == 7.0, content="true")
}

///|
test "strnum decides numeric vs string comparison" {
  inspect(VNum(9.0).cmp(VStrnum("10")) < 0, content="true")
  inspect(VStr("10").cmp(VNum(9.0)) < 0, content="true")
  inspect(VUninit.cmp(VNum(0.0)) == 0, content="true")
  inspect(VStrnum(" 10").cmp(VNum(10.0)) == 0, content="true")
  inspect(VNum(10.0).cmp(VStr("9")) < 0, content="true")
  inspect(v_input("3x").is_pure_str(), content="true")
  inspect(v_input("3").is_pure_str(), content="false")
}

///|
test "truthiness" {
  inspect(VUninit.is_true(), content="false")
  inspect(VStr("").is_true(), content="false")
  inspect(VStr("0").is_true(), content="true")
  inspect(VStrnum("0").is_true(), content="false")
  inspect(VNum(0.0).is_true(), content="false")
  inspect(VNum(0.5).is_true(), content="true")
}

///|
test "number to string" {
  inspect(format_number(1500.0, "%.6g"), content="1500")
  inspect(format_number(1000000.0, "%.6g"), content="1000000")
  inspect(format_number(3.14, "%.6g"), content="3.14")
  inspect(format_number(0.000001, "%.6g"), content="1e-06")
  inspect(format_number(-0.0, "%.6g"), content="0")
  inspect(format_number(1.0e19, "%.6g"), content="1e+19")
  inspect(format_number(12345678.9, "%.6g"), content="1.23457e+07")
  inspect(format_number(2.5, "%.2f"), content="2.50")
}
