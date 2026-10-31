#!/bin/sh
mkdir results || exit 1
failed=0
for stem in publicWraps textWraps; do
  ./pswrap -a -r -S shlib.h -h results/$stem.h -o results/$stem.c $stem.psw > results/$stem.log 2>&1
  status=$?
  echo "$stem:$status" >> results/status.log
  if test "$status" -ne 0 || test ! -s results/$stem.h || test ! -s results/$stem.c; then failed=1; fi
done
for stem in graphicOps privateWraps image imageWraps packagesWraps wsMemoryWraps; do
  ./pswrap -a -r -S shlib.h -h results/$stem.h -o results/$stem.m $stem.pswm > results/$stem.log 2>&1
  status=$?
  echo "$stem:$status" >> results/status.log
  if test "$status" -ne 0 || test ! -s results/$stem.h || test ! -s results/$stem.m; then failed=1; fi
done
tar cf ../appkit-pswrap-results.tar results || failed=1
exit "$failed"
