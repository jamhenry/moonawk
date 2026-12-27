#!/bin/sh
# Self-checking POSIX.1-2017 locale semantics suite.
#
# Every case runs the interpreter under an explicit locale environment and
# compares output bytes against built-in locale profiles, so results do not
# depend on locales installed on the host. Each bad result prints
# "BAD: locale.sh <label>".
#
# Expects the harness layout: $awk points at the interpreter (default
# ../a.out) and the current directory is writable.

awk=${awk-../a.out}

fail() {
  echo "BAD: locale.sh $1"
}

check() {
  if ! cmp -s "$2" "$3"; then
    fail "$1"
    echo "  expected:"
    od -A d -tx1 "$2" | head -5 | sed 's/^/  /'
    echo "  actual:"
    od -A d -tx1 "$3" | head -5 | sed 's/^/  /'
  fi
}

# Input files with raw bytes: UTF-8 "café", Latin-1 "café", a numeric
# column, and single-character separators.
printf 'caf\303\251\n' > loc_utf8
printf 'caf\351\n' > loc_lat1
printf '1,5\n2.5\n3,25\n' > loc_nums
printf 'a\351b\n' > loc_sep_lat1
printf 'a\303\251b\n' > loc_sep_utf8

# --- LC_NUMERIC -----------------------------------------------------------

LC_ALL=de_DE.UTF-8 "$awk" 'BEGIN { print 3.14, 0.01, 12.5 ""; printf "|%.2f|%.1e|%g|%d|%s|\n", 3.14159, 1200, 1000.25, "4,9", 12.5 }' >loc_out
printf '3,14 0,01 12,5\n|3,14|1,2e+03|1000,25|4|12,5|\n' >loc_exp
check "LC_NUMERIC output radix" loc_exp loc_out

LC_ALL=de_DE.UTF-8 "$awk" '{ print $1 + 0, ($1 == 1.5), ($1 < 2) }' loc_nums >loc_out
printf '1,5 1 1\n2,5 0 0\n3,25 0 0\n' >loc_exp
check "LC_NUMERIC input radix" loc_exp loc_out

LC_ALL=de_DE.UTF-8 "$awk" 'BEGIN { print ("1,5" + 0), ("1.5" + 0), (" 1,5 " + 0) }' >loc_out
printf '1,5 1,5 1,5\n' >loc_exp
check "LC_NUMERIC string conversion" loc_exp loc_out

LC_ALL=de_DE.UTF-8 "$awk" 'BEGIN { CONVFMT="%.2f"; OFMT="%.3f"; x=1.5; a[x]=1; for (k in a) print k; print x }' >loc_out
printf '1,50\n1,500\n' >loc_exp
check "LC_NUMERIC CONVFMT and OFMT" loc_exp loc_out

LC_ALL=de_DE.UTF-8 "$awk" -v x=1,5 'BEGIN { print x + 1, (x == 1.5) }' >loc_out
printf '2,5 1\n' >loc_exp
check "LC_NUMERIC -v assignment" loc_exp loc_out

printf 'hi\n' | LC_ALL=de_DE.UTF-8 "$awk" '{ print x + 1 }' x=1,5 >loc_out
printf '2,5\n' >loc_exp
check "LC_NUMERIC operand assignment" loc_exp loc_out

# Precedence: non-empty LC_ALL > category variable > LANG > C default.
LC_ALL=de_DE.UTF-8 LC_NUMERIC=C.UTF-8 "$awk" 'BEGIN { print 3.14 }' >loc_out
printf '3,14\n' >loc_exp
check "precedence LC_ALL over LC_NUMERIC" loc_exp loc_out

LC_ALL= LC_NUMERIC=de_DE.UTF-8 LANG=en_US.UTF-8 "$awk" 'BEGIN { print 3.14 }' >loc_out
printf '3,14\n' >loc_exp
check "precedence LC_NUMERIC over LANG" loc_exp loc_out

LC_ALL= LANG=de_DE.UTF-8 LC_NUMERIC=C.UTF-8 "$awk" 'BEGIN { print 3.14 }' >loc_out
printf '3.14\n' >loc_exp
check "precedence LC_NUMERIC C over LANG" loc_exp loc_out

LC_ALL= LANG=de_DE.UTF-8 LC_NUMERIC= "$awk" 'BEGIN { print 3.14 }' >loc_out
printf '3,14\n' >loc_exp
check "empty LC_NUMERIC falls back to LANG" loc_exp loc_out

LC_ALL=de_CH.UTF-8 "$awk" 'BEGIN { print 3.14 }' >loc_out
printf '3.14\n' >loc_exp
check "Swiss locale radix" loc_exp loc_out

LC_ALL=POSIX "$awk" 'BEGIN { print ("a" < "B"), 3.14 }' >loc_out
printf '0 3.14\n' >loc_exp
check "POSIX locale profile" loc_exp loc_out

# --- LC_CTYPE -------------------------------------------------------------

LC_ALL=en_US.UTF-8 "$awk" '{ print length($0), substr($0, 4, 1), toupper($0), ($0 ~ /^[[:alpha:]]+$/) }' loc_utf8 >loc_out
printf '4 \303\251 CAF\303\211 1\n' >loc_exp
check "LC_CTYPE UTF-8 characters" loc_exp loc_out

LC_ALL=C "$awk" '{ print length($0), ($0 ~ /^[[:alpha:]]+$/), substr($0, 4, 1) }' loc_utf8 >loc_out
printf '5 0 \303\n' >loc_exp
check "LC_CTYPE C bytes on UTF-8 input" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" '{ print length($0), ($0 ~ /^[[:alpha:]]+$/), toupper($0) }' loc_lat1 >loc_out
printf '4 1 CAF\311\n' >loc_exp
check "LC_CTYPE Latin-1 input" loc_exp loc_out

LC_ALL=C "$awk" '{ print length($0), ($0 ~ /^[[:alpha:]]+$/) }' loc_lat1 >loc_out
printf '4 0\n' >loc_exp
check "LC_CTYPE C on Latin-1 input" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" 'BEGIN { s = "\351t\351"; print length(s), toupper(s), tolower("CAF\311") }' >loc_out
printf '3 \311T\311 caf\351\n' >loc_exp
check "LC_CTYPE Latin-1 escapes" loc_exp loc_out

LC_ALL=C "$awk" 'BEGIN { s = "\351t\351"; print length(s), toupper(s), tolower("CAF\311") }' >loc_out
printf '3 \351T\351 caf\311\n' >loc_exp
check "LC_CTYPE C escapes" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" 'BEGIN { print ("\351" ~ /[[:alpha:]]/), ("\351" ~ /[[:lower:]]/), ("\311" ~ /[[:upper:]]/) }' >loc_out
printf '1 1 1\n' >loc_exp
check "LC_CTYPE Latin-1 classes" loc_exp loc_out

LC_ALL=C "$awk" 'BEGIN { print ("\351" ~ /[[:alpha:]]/), ("\351" ~ /[[:lower:]]/), ("\311" ~ /[[:upper:]]/) }' >loc_out
printf '0 0 0\n' >loc_exp
check "LC_CTYPE C classes" loc_exp loc_out

LC_ALL=C.UTF-8 "$awk" '{ print split($0, a, ""), (a[4] ~ /[[:alpha:]]/) }' loc_utf8 >loc_out
printf '4 1\n' >loc_exp
check "LC_CTYPE UTF-8 empty FS split" loc_exp loc_out

LC_ALL=C "$awk" '{ print split($0, a, ""), (a[4] ~ /[[:alpha:]]/) }' loc_utf8 >loc_out
printf '5 0\n' >loc_exp
check "LC_CTYPE C empty FS split" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" '{ print split($0, a, ""), (a[4] ~ /[[:alpha:]]/) }' loc_utf8 >loc_out
printf '5 1\n' >loc_exp
check "LC_CTYPE Latin-1 on UTF-8 input" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" -v 'x=caf\351' 'BEGIN { print length(x), toupper(x) }' >loc_out
printf '4 CAF\311\n' >loc_exp
check "LC_CTYPE -v escape decoding" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" -F '\351' '{ print NF, $2 }' loc_sep_lat1 >loc_out
printf '2 b\n' >loc_exp
check "LC_CTYPE Latin-1 -F separator" loc_exp loc_out

LC_ALL=C.UTF-8 "$awk" -F 'é' '{ print NF, $2 }' loc_sep_utf8 >loc_out
printf '2 b\n' >loc_exp
check "LC_CTYPE UTF-8 -F separator" loc_exp loc_out

# KOI8-R profile: raw Cyrillic bytes, case/classes, escapes, -v, -F and file literals.
printf '\313\317\324 \304\317\315\n' > loc_koi8
LC_ALL=ru_RU.KOI8-R "$awk" '{ print NF, length($1), $2, toupper($1), ($1 ~ /^[[:alpha:]]+$/) }' loc_koi8 >loc_out
printf '2 3 \304\317\315 \353\357\364 1\n' >loc_exp
check "LC_CTYPE KOI8-R input" loc_exp loc_out

LC_ALL=ru_RU.KOI8-R "$awk" 'BEGIN { print length("\301"), (toupper("\301") == "\341"), ("\232" ~ /[[:space:]]/), ("\200" ~ /[[:cntrl:]]/), ("\301" ~ /[[:alpha:]]/) }' >loc_out
printf '1 1 1 0 1\n' >loc_exp
check "LC_CTYPE KOI8-R escapes and classes" loc_exp loc_out

LC_ALL=ru_RU.KOI8-R "$awk" -v 'x=\313\317\324' 'BEGIN { print length(x), toupper(x) }' >loc_out
printf '3 \353\357\364\n' >loc_exp
check "LC_CTYPE KOI8-R -v escape decoding" loc_exp loc_out

printf '\304\301\315\n' > loc_sep_koi8
LC_ALL=ru_RU.KOI8-R "$awk" -F '\301' '{ print NF, $1, $2 }' loc_sep_koi8 >loc_out
printf '2 \304 \315\n' >loc_exp
check "LC_CTYPE KOI8-R -F separator" loc_exp loc_out

printf 'BEGIN { s = "' > loc_prog_koi8
printf '\313\317\324' >> loc_prog_koi8
printf '" ; print length(s), toupper(s) }\n' >> loc_prog_koi8
LC_ALL=ru_RU.KOI8-R "$awk" -f loc_prog_koi8 >loc_out
printf '3 \353\357\364\n' >loc_exp
check "LC_CTYPE KOI8-R program file literal" loc_exp loc_out

LC_ALL= LC_CTYPE=ru_RU.KOI8-R LC_NUMERIC=C.UTF-8 LC_COLLATE=C.UTF-8 "$awk" '{ print length($1), 3.14 }' loc_koi8 >loc_out
printf '3 3.14\n' >loc_exp
check "LC_CTYPE KOI8-R category independence" loc_exp loc_out

LC_ALL=ru_RU.UNKNOWN "$awk" 'BEGIN { print (toupper("\341") == "\341"), ("\341" ~ /[[:alpha:]]/) }' >loc_out
printf '1 0\n' >loc_exp
check "LC_CTYPE unknown codeset falls back to C" loc_exp loc_out

# --- LC_COLLATE -----------------------------------------------------------

LC_ALL=en_US.UTF-8 "$awk" 'BEGIN { print ("a" < "B"), ("é" < "f"), ("a" < "A"), ("resume" < "résumé"), ("résumé" < "resumf") }' >loc_out
printf '1 1 1 1 1\n' >loc_exp
check "LC_COLLATE en_US" loc_exp loc_out

LC_ALL=C "$awk" 'BEGIN { print ("a" < "B"), ("é" < "f"), ("a" < "A"), ("resume" < "résumé"), ("résumé" < "resumf") }' >loc_out
printf '0 0 0 1 0\n' >loc_exp
check "LC_COLLATE C" loc_exp loc_out

LC_ALL=C.UTF-8 "$awk" 'BEGIN { print ("a" < "B"), ("é" < "f"), ("a" < "A"), ("resume" < "résumé"), ("résumé" < "resumf") }' >loc_out
printf '0 0 0 1 0\n' >loc_exp
check "LC_COLLATE C.UTF-8" loc_exp loc_out

LC_ALL= LC_COLLATE=en_US.UTF-8 LC_CTYPE=C.UTF-8 LANG=C.UTF-8 "$awk" 'BEGIN { print ("a" < "B") }' >loc_out
printf '1\n' >loc_exp
check "LC_COLLATE category precedence" loc_exp loc_out

LC_ALL=sv_SE.UTF-8 "$awk" 'BEGIN { print ("z" < "å"), ("å" < "ä"), ("ä" < "ö"), ("ö" < "b") }' >loc_out
printf '1 1 1 0\n' >loc_exp
check "LC_COLLATE Swedish tailoring" loc_exp loc_out

LC_ALL=da_DK.UTF-8 "$awk" 'BEGIN { print ("z" < "æ"), ("æ" < "ø"), ("ø" < "å"), ("å" < "b") }' >loc_out
printf '1 1 1 0\n' >loc_exp
check "LC_COLLATE Danish tailoring" loc_exp loc_out

LC_ALL=es_ES.UTF-8 "$awk" 'BEGIN { print ("n" < "ñ"), ("ñ" < "o") }' >loc_out
printf '1 1\n' >loc_exp
check "LC_COLLATE Spanish tailoring" loc_exp loc_out

LC_ALL=en_US.UTF-8 "$awk" 'BEGIN { print ("A" ~ /[a-z]/), ("B" ~ /[a-c]/), ("á" ~ /[[=a=]]/), ("b" ~ /[[=a=]]/), ("xy" ~ /x[z-a]y/) }' >loc_out
printf '1 1 1 0 1\n' >loc_exp
check "LC_COLLATE bracket ranges and equivalence" loc_exp loc_out

LC_ALL=C.UTF-8 "$awk" 'BEGIN { print ("A" ~ /[a-z]/), ("á" ~ /[[=a=]]/), ("a" ~ /[[=a=]]/) }' >loc_out
printf '0 0 1\n' >loc_exp
check "LC_COLLATE C.UTF-8 bracket ranges" loc_exp loc_out

LC_ALL=en_US.ISO-8859-1 "$awk" 'BEGIN { print ("\351" < "f"), ("\311" < "f"), ("\310" ~ /[a-z]/) }' >loc_out
printf '1 1 1\n' >loc_exp
check "LC_COLLATE Latin-1" loc_exp loc_out

LC_ALL=C "$awk" 'BEGIN { print ("\351" < "f"), ("\310" ~ /[a-z]/) }' >loc_out
printf '0 0\n' >loc_exp
check "LC_COLLATE C on Latin-1 escapes" loc_exp loc_out

# --- LC_MESSAGES ----------------------------------------------------------

LC_ALL=de_DE.UTF-8 "$awk" 'BEGIN { 1 + }' >loc_err 2>&1
status=$?
if [ "$status" -ne 2 ]; then
  fail "LC_MESSAGES exit status"
elif ! grep -q 'syntax error' loc_err; then
  fail "LC_MESSAGES English diagnostics"
fi
