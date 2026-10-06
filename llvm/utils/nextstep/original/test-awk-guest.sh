#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run with the source-built executable in a disposable NeXTSTEP guest.
awk=${1:-./awk}
pass=0
fail=0
check() {
  if test "$1" = 0; then pass=`expr "$pass" + 1`; echo "PASS $2";
  else fail=`expr "$fail" + 1`; echo "FAIL $2 status=$1"; fi
}
echo 'alpha 1
beta 2' > awk82-input
"$awk" 'BEGIN {print 2+3; exit}' > awk82-actual
status=$?
echo 5 > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? inline
"$awk" '{print $2}' awk82-input > awk82-actual
status=$?
echo '1
2' > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? fields
"$awk" '$2 > 1 {print $1}' awk82-input > awk82-actual
status=$?
echo beta > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? condition
"$awk" '/^alpha/ {print $1}' awk82-input > awk82-actual
status=$?
echo alpha > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? regex
echo 'BEGIN {print "file"}
{s += $2}
END {print s}' > awk82-program
"$awk" -f awk82-program awk82-input > awk82-actual
status=$?
echo 'file
3' > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? program-file
"$awk" 'BEGIN {for(i=1;i<=3;i++) s+=i; print s; exit}' > awk82-actual
status=$?
echo 6 > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? loop
"$awk" '{a[$1]=$2} END {print a["alpha"]+a["beta"]}' awk82-input > awk82-actual
status=$?
echo 3 > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? arrays
"$awk" 'BEGIN {print sqrt(9), exp(0), log(1); exit}' > awk82-actual
status=$?
echo '3 1 0' > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? math
"$awk" 'BEGIN {print substr("abcdef",2,3), index("abcdef","cd"); exit}' > awk82-actual
status=$?
echo 'bcd 3' > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? strings
"$awk" '{print NR, NF}' awk82-input > awk82-actual
status=$?
echo '1 2
2 2' > awk82-expected
/bin/cmp awk82-actual awk82-expected; cmp=$?
test "$status" = 0 -a "$cmp" = 0; check $? record-counts
echo "LLVM-NEXTSTEP-AWK-SMOKE pass=$pass fail=$fail"
test "$pass" = 10 -a "$fail" = 0
