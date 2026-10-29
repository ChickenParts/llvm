# Original WindowServer name registration probe

`lookup.c` is an independent client of the original public Mach-port name
`NextStep(tm) Window Server`. It calls the genuine netname lookup routine and
requires a successful result with a non-null send right. This establishes name
lookup only: it does not create a DPS context, send drawing requests or test
events.

Build through Ninja with the qualified source-built static startup/runtime link
plan, compiler-rt, and SDK declaration headers. The 2026-10-28 run used canonical
Clang `eec9c52a8974`, M68040 soft-float, GNU89 and O0, without symbol aliases or
SDK runtime archives. Exact compile/link command arrays, runtime input hashes
and compiler hash are recorded in
`/mnt/build/llvm/next267-nameservice-20261028/PROBE-INPUTS.json`; its `probe.ninja`
provides the compile/link targets. Preserve input identities when replaying it.

In an owned fresh headless source-kernel guest, start the installed name service
with `/usr/etc/nmserver -nonet` before the original source-built server. This is
the exact prerequisite in the installed `/etc/rc`. A single-user shell does not
run that rc step automatically. Without it, the server can stay alive with a
gray framebuffer while waiting inside `netname_check_in`; that is not listener
readiness and is not evidence of a compiler failure.

Arrange the entire probe script before starting WindowServer, since the server
takes keyboard ownership. Record its PID immediately, launch this client after
startup, retain its output and exit status, and sample `kill -0` independently.
Use separate fresh output directories, preserve original binaries and sources,
and export results read-only after stopping the owned guest. Do not use installed
`ps` output as proof against a different source kernel; its nlist assumptions may
not match. TCP netstat output does not establish Mach-port registration.

Expected client output includes `NEXT_WINDOWSERVER_NAME_LOOKUP_PASS` and exit 0.
The accepted run returned `status=0 port=12 nameserver=5`, while an external
code-fingerprinted hardware breakpoint observed the server complete registration
with its own task-local listen port 14. Port names are task-local; the client's
12 and server's 14 need not be equal. Three liveness probes ten guest seconds
apart also passed. Optional NeXTdimension driver warnings remain #266.

## Retained DPS client rendering

`pft-render.ps` and `pft-client.sh` are independent acceptance fixtures, not
patches to archived sources. The shell fixture belongs in a fresh disposable
guest as `/private/tmp/client.sh`; place the PostScript fixture at
`/private/tmp/draw.ps` and the qualified native lookup executable at
`/private/tmp/lookup`. It expects the accepted source server and its matching
VM under `/private/tmp/nextvm/source/DEVELOP-mc68020/`. Launch the headless guest
through its owned Ninja target, transfer the fixtures, then run the shell script
once. It refuses an existing result directory and preserves installed binaries.

The script starts the rc-prescribed original name service, waits for a genuine
successful lookup, and selects the source server's public name explicitly for
the installed `/usr/bin/pft`. A fixed startup delay was insufficient in an
earlier experiment. The original client's default bootstrap selection is not
accepted by this explicit-name test. Original pft and its fixed-VM libNeXT/libsys
dependencies are retained OS binaries, not source-built outputs of this fixture.

The PostScript creates a 320 by 240 retained window at (100,100), paints white
and three black bars, orders it on screen, flushes graphics, and reports its
bounds. The pipe sends an initial newline to exercise pft's stdin-triggered
`DPSFlushContext`. It then holds stdin open for inspection. Repeated output
markers make callback output visible despite redirected client stdio buffering;
they do not themselves prove pixels. The script records three liveness samples
and `CLIENT_HELD_FOR_REVIEW`, then waits for the held client. Stop the owned guest
after capturing evidence and stop any owned exporter; this fixture has no
automatic process-kill deadline.

Capture the framebuffer while the context is held. EOF makes pft destroy its
context, and the server removes that context's windows, so a gray screenshot
after EOF cannot establish a rendering failure. Separate normal-EOF controls
passed with client exit zero. The held fixture intentionally does not claim a
normal client exit.

On the accepted 1120 by 832 framebuffer, the window occupies x=100..419 and
y=492..731. Its rectangle contains exactly 28,800 black and 48,000 white pixels.
The bars have width 80 and heights 180, 120 and 60. The surrounding desktop is
gray (85,85,85). Retain the full-resolution image, pixel measurement, exported
logs, payload identities and stopped-image extraction receipt. This is a
minimal original-framework DPS drawing check, not input-event, AppKit or complete
desktop acceptance. Qualification: `llvm/docs/plans/2026-10-28-next98-dps-client.md`.
