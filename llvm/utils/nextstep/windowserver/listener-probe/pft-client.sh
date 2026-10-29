#!/bin/sh
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
PATH=/bin:/usr/bin:/usr/ucb:/etc
export PATH
out=/private/tmp/dps98
mkdir "$out" || exit 90
/usr/etc/nmserver -nonet > "$out/nmserver.log" 2>&1
echo NMSERVER_LAUNCH=$? > "$out/status.txt"
cd /private/tmp/nextvm/source/DEVELOP-mc68020 || exit 91
./PS </dev/null > "$out/server.log" 2>&1 &
server=$!
echo "$server" > "$out/server.pid"
sync
while :
do
 /private/tmp/lookup > "$out/lookup.log" 2>&1
 status=$?
 echo LOOKUP_ATTEMPT=$status >> "$out/status.txt"
 if test "$status" = 0; then break; fi
 kill -0 "$server" || exit 92
 sleep 1
done
( echo; while test ! -f "$out/close-input"; do sleep 1; done ) | /usr/bin/pft -r -NXHost '' -NXPSName 'NextStep(tm) Window Server' -f /private/tmp/draw.ps > "$out/client.log" 2>&1 &
client=$!
echo "$client" > "$out/client.pid"
for sample in 1 2 3
do
 sleep 10
 kill -0 "$server"
 echo SERVER_${sample}=$? >> "$out/status.txt"
 kill -0 "$client"
 echo CLIENT_${sample}=$? >> "$out/status.txt"
 sync
done
echo CLIENT_HELD_FOR_REVIEW >> "$out/status.txt"; sync
wait "$client"
echo CLIENT_EXIT=$? >> "$out/status.txt"
echo PROBES_COMPLETE >> "$out/status.txt"
sync
