#!/bin/sh
mkdir results
for stem in publicWraps textWraps; do
  ./pswrap -a -r -S shlib.h -h results/$stem.h -o results/$stem.c $stem.psw > results/$stem.log 2>&1
  echo "$stem:$?" >> results/status.log
done
for stem in graphicOps privateWraps image imageWraps packagesWraps wsMemoryWraps; do
  ./pswrap -a -r -S shlib.h -h results/$stem.h -o results/$stem.m $stem.pswm > results/$stem.log 2>&1
  echo "$stem:$?" >> results/status.log
done
tar cf ../appkit-pswrap-results.tar results
