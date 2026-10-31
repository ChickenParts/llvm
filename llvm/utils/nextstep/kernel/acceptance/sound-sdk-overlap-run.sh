#!/bin/sh
PATH=/bin:/usr/bin:/usr/ucb:/etc:/usr/etc
export PATH
cp /etc/rc.local.sound279-save /etc/rc.local
cd /usr/local/llvm-sound279 || exit 90
kl_util -a /usr/lib/kern_loader/Audio/audio_reloc > run.log 2>&1
echo AUDIO_ADD=$? >> run.log
kl_util -l audio >> run.log 2>&1
echo AUDIO_LOAD=$? >> run.log
while ! ./sound265-ready-sdk >> run.log 2>&1; do sleep 1; done
./overlap mix1.snd queue1.ready queue2.ready 1 > first.log 2>&1 &
p1=$!
./overlap mix2.snd queue2.ready queue1.ready 2 > second.log 2>&1 &
p2=$!
wait $p1
echo FIRST_EXIT=$? >> run.log
wait $p2
echo SECOND_EXIT=$? >> run.log
sync
echo OVERLAP_DONE >> run.log
sync
/etc/halt
