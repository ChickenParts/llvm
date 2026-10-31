#!/bin/sh
rm -f ../appkit-pswrap-results.tar || exit 1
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
if test "$failed" -eq 0; then
  tar cf ../appkit-pswrap-results.tar results || failed=1
fi
if test "$failed" -ne 0; then rm -f ../appkit-pswrap-results.tar; fi
exit "$failed"
