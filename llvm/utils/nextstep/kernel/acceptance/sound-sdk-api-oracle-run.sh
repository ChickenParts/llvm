#!/bin/sh
PATH=/bin:/usr/bin:/usr/ucb:/etc:/usr/etc
export PATH
cp /etc/rc.local.sound279-save /etc/rc.local
cd /usr/local/llvm-sound279 || exit 90
kl_util -a /usr/lib/kern_loader/Audio/audio_reloc > run.log 2>&1
kl_util -l audio >> run.log 2>&1
kl_util -s audio >> run.log 2>&1
while ! ./sound265-ready-sdk >> run.log 2>&1; do sleep 2; done
(
  echo ready > mix1.ready
  while test ! -f mix2.ready; do sleep 1; done
  ./sound265-sdk mix1.snd > mix1.log 2>&1
  echo MIX1_EXIT=$? >> mix1.log
) &
m1=$!
(
  echo ready > mix2.ready
  while test ! -f mix1.ready; do sleep 1; done
  ./sound265-sdk mix2.snd > mix2.log 2>&1
  echo MIX2_EXIT=$? >> mix2.log
) &
m2=$!
wait $m1
echo MIX1_WAIT=$? >> run.log
wait $m2
echo MIX2_WAIT=$? >> run.log
sync
./owners first.ready second.ready first.released 1 > first.log 2>&1 &
p1=$!
./owners second.ready first.ready first.released 2 > second.log 2>&1 &
p2=$!
wait $p1
echo FIRST_EXIT=$? >> run.log
wait $p2
echo SECOND_EXIT=$? >> run.log
./hold > holder.log 2>&1 &
holder=$!
while test ! -f holder.ready; do sleep 1; done
./sound265-low-native test.snd > native.log 2>&1
echo NATIVE_EXIT=$? >> native.log
echo done > holder.done
sync
wait $holder
echo HOLDER_EXIT=$? >> run.log
sync
echo OWNERS_DONE >> run.log
sync
/etc/halt
