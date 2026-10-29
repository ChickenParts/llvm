# WindowServer startup listener acceptance

Follow-up to the aggregate-return qualification: the original server now passes
process liveness and public Mach-port registration/lookup checks. These tests
used the same server SHA256
`db57d3b611cf62d00869bfe0cab43fba87ac648b903a51a95ce314301d23cf5a`,
accepted fresh VM, pinned reviewed headless QEMU and source-built mk-108.1 kernel.
No compiler, archived source, source-repair profile or shared build was changed
for this follow-up.

## Diagnostic control

`next267-readiness-20261028` records three successful `kill -0` probes, ten guest
seconds apart, and code-verified entry into original `_PSListener` at 0x6788.
`next267-listener-rpc-20261028` then records both `port_allocate` calls returning
zero, listen port 14, task port 4 and name server port 5. Execution reaches
`netname_check_in`, but not its registration-complete checkpoint. The process
remains alive. This distinguishes registration wait from a crash or failed port
allocation. Empty TCP netstat output is not Mach listener acceptance.

Read-only extraction of installed `/etc/rc` identifies its exact missing
single-user prerequisite: `/usr/etc/nmserver -nonet`. The script says the service
provides name-to-port mapping and must start before drivers register names.

## Prerequisite-present result

In `next267-nameservice-20261028`, a fresh disposable child starts that installed
service before the unchanged original source server. `NMSERVER_LAUNCH=0`;
three scheduled liveness probes return zero and `PROBES_COMPLETE` is exported.
External hardware checkpoints validate original code bytes, then observe both
allocations and registration completion at 0x6802 with server listen port 14.
The debugger removes all owned breakpoints and detaches normally.

An independent client, built using canonical Clang and the qualified native
static runtime, returns `LOOKUP status=0 port=12 nameserver=5`, prints
`NEXT_WINDOWSERVER_NAME_LOOKUP_PASS`, and exits zero. The returned port number is
task-local. Exported client and probe script bytes match their host payloads.
The gray framebuffer and cursor remain visible; no BitPiece assertion occurs.
The retained server log contains the same optional NeXTdimension import warnings
tracked by #266. No warning was suppressed or driver acceptance claimed.

The installed name-service executable is a retained OS dependency, not newly
source-built in this run. Its SHA256 is
`17908a3e75abc13898d836ea134ae4cf24c21601566bcda4d4983b4a8b0eec3e`;
installed rc SHA256 is
`8823714df10d083f7183304781ede8c3dff3511043aba7cd10200eeb9bb3b104`.
The independent lookup executable SHA256 is
`e1c4fdf5ab1c5ce363b4d0a97e3143e0967a2ccd7b6028386810d9dd925f6af1`.

Evidence roots above are under `/mnt/build/llvm/`. They retain launch pins,
RPC-TRACE.json, full-resolution screenshots, exact probe commands, runtime
input identities, exported status/logs and stopped-image extraction receipts.
All owned QEMU and read-only exporters were stopped; host-visible cleanup was
verified.

This completes the #267 assertion/root-cause and startup-liveness/listener gates.
Actual DPS context creation, client drawing, input events and full desktop remain
#98 work (including #147's event ABI qualification). Large aggregate/layout
ABI work remains #268. None is implied by successful name lookup.
