#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Run on a disposable NeXTSTEP guest with the generated bundle directory.
cd "${1:-/tmp/next82u1}" || exit 1
pass=0
fail=0
check() {
  if test "$1" = 0; then pass=`expr "$pass" + 1`; echo "PASS $2";
  else fail=`expr "$fail" + 1`; echo "FAIL $2 status=$1"; fi
}
echo 'alpha
beta' > in
./echo -n alpha beta > actual
echo 'alpha beta' | /bin/dd bs=1 count=10 > expected 2>/dev/null
/bin/cmp actual expected; check $? echo
# This wc accepts one option cluster; its default prints lines/words/bytes.
./wc in > actual
/bin/grep '2.*2.*11' actual >/dev/null; check $? wc
echo "alpha
gamma" > changed
echo "2c2
< beta
---
> gamma" > diff_expected
./diff in changed > actual; diff_rc=$?
if test "$diff_rc" = 1; then /bin/cmp actual diff_expected; check $? diff; else check 1 diff; fi
# diffh reports the unmatched EOF tail as an open-ended range.
echo '2,$c2,$
< beta
---
> gamma' > diffh_expected
./diffh in changed > actual; diff_rc=$?
if test "$diff_rc" = 1; then /bin/cmp actual diffh_expected; check $? diffh; else check 1 diffh; fi
echo 'zeta
alpha
alpha
beta' > unsorted
./sort unsorted > actual
echo 'alpha
alpha
beta
zeta' > expected
/bin/cmp actual expected; check $? sort
./cat in > actual; /bin/cmp actual in; check $? cat
./head -1 in > actual; echo alpha > expected
/bin/cmp actual expected; check $? head
./tee copied < in > actual
/bin/cmp actual in && /bin/cmp copied in; check $? tee
echo "alpha
alpha
beta" > repeated
echo "alpha
beta" > expected
./uniq repeated > actual
/bin/cmp actual expected; check $? uniq
echo '2 3+p' | ./dc > actual
/bin/grep '^5$' actual >/dev/null; check $? dc
./compress -c payload > payload.Z && ./compress -d -c payload.Z > decoded && /bin/cmp payload decoded
check $? compress
./tbl table > actual
/bin/grep hello actual >/dev/null; check $? tbl
echo "LLVM-NEXTSTEP-UTILITIES-SMOKE pass=$pass fail=$fail"
test "$pass" = 12 && test "$fail" = 0
