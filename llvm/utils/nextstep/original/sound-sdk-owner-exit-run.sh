#!/bin/sh
PATH=/bin:/usr/bin:/usr/ucb:/etc:/usr/etc
export PATH
cp /etc/rc.local.sound279-save /etc/rc.local
cd /usr/local/llvm-sound279 || exit 90
kl_util -a /usr/lib/kern_loader/Audio/audio_reloc > run.log 2>&1
kl_util -l audio >> run.log 2>&1
kl_util -s audio >> run.log 2>&1
while ! ./sound265-ready-sdk >> run.log 2>&1; do sleep 2; done
./owners first.ready second.ready first.released 1 > first.log 2>&1 &
p1=$!
./owners second.ready first.ready first.released 2 > second.log 2>&1 &
p2=$!
wait $p1
echo FIRST_EXIT=$? >> run.log
echo exited > first.released
sync
wait $p2
echo SECOND_EXIT=$? >> run.log
sync
echo OWNERS_DONE >> run.log
sync
/etc/halt
