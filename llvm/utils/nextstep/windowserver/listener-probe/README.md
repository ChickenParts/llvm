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
