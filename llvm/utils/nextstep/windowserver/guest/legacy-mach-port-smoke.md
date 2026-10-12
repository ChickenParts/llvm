# Legacy Mach port compatibility guest smoke

`legacy-mach-port-smoke.c` is a small guest executable for the #140
compatibility closure. Link it against the original libc-34.1 `compat.c`
archive and the output-only `pscrt0` object produced by
`nextstep-windowserver-legacy-mach-compat`. The startup object calls the SDK
`mach_init` callback first, then calls the original `compat_init`, then runs
the cthread callback and `main`. The smoke program never initializes the
compatibility set itself.

The checks prove that startup created the executable-owned `PORT_ENABLED` set
and that the value names a real `PORT_TYPE_SET`. The test then calls the SDK's
real `port_allocate`, `port_type`, `port_status`, and `port_deallocate`
interfaces together with the original `port_enable` and `port_disable`
compatibility functions. It covers null-port no-ops, the
`KERN_NOT_IN_SET`-to-`KERN_SUCCESS` mapping, addition and removal from the
set, and observed membership before and after the operations.

The #140 overlay includes the maintained
`guest/LegacyMachPortSmoke.cmake` fragment after declaring the compatibility
target; it defines the fixture's Ninja target:

```cmake
include("${CMAKE_CURRENT_SOURCE_DIR}/guest/LegacyMachPortSmoke.cmake")
```

Build the fixture only after root has completed the independent overlay build.
For the current root acceptance layout:

```sh
BUILD=/mnt/build/llvm/next98-root-acceptance-20261012
LLVM=/mnt/build/llvm/metachicken-llvm
ninja -C "$BUILD" nextstep-windowserver-legacy-mach-compat-guest-smoke
EXE="$BUILD/generated/legacy-mach/legacy-mach-port-smoke"
MAP="$EXE.map"
sha256sum "$EXE" "$MAP"
"$LLVM/bin/llvm-nm" -m "$EXE" | rg 'compat_init|port_enable|port_disable|PORT_ENABLED|xxx_PORT_ENABLED'
TFTP=/mnt/build/llvm/nextstep-bringup/guest-runs/next82-sound-runtime-20261012/tftp
cp "$EXE" "$TFTP/issue140-legacy-mach-port-smoke"
sha256sum "$TFTP/issue140-legacy-mach-port-smoke"
```

Before copying the payload to a guest, inspect the map and symbol table. The
link map should attribute `_compat_init`, `_port_enable`, `_port_disable`, and
`_PORT_ENABLED` to the local legacy compatibility archive, and the three
`_port_set_*` APIs to SDK `libsys_s.a`. There must be no reference to or alias
for `_xxx_PORT_ENABLED`. Confirm the executable uses the adapted startup
object, not the unmodified original `pscrt0.o`.

Root already has a disposable NeXTSTEP 3.1 guest at a shell with host TFTP
address `128.135.11.1`; use that guest rather than launching a competing QEMU.
Place the uniquely named executable in that guest run's configured TFTP root,
then enter these commands on the guest:

```text
mkdir -p /tmp/issue140-port-smoke
cd /tmp/issue140-port-smoke
tftp 128.135.11.1
binary
get issue140-legacy-mach-port-smoke legacy-mach-port-smoke
quit
chmod 755 legacy-mach-port-smoke
./legacy-mach-port-smoke
echo LEGACY_MACH_PORT_SMOKE_STATUS=$?
```

Acceptance requires the
`LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-PASS checks=11 failures=0 exit=0` line and
shell status `0`. Record the marker, exit status, executable hash, link map hash,
and screenshot in a new run-specific receipt. Keep the pre-existing guest
disks, payload directories, and acceptance receipts unchanged.

## Recorded acceptance

On 2026-10-12 the root acceptance executable with SHA-256
`962c795977d1fff90a2b2500545291edba802d1a1de33e1c66ccb835a2ae2aa5`
passed all 11 checks in the existing NeXTSTEP 3.1 guest and returned status 0.
The receipt and screenshot are retained under
`/mnt/build/llvm/next98-compat-guest-acceptance-20261012/`, in
`observation-962c795977d1fff90a2b2500545291edba802d1a1de33e1c66ccb835a2ae2aa5.json`
and `screen-guest-20261012T121418Z.ppm`. The run used a unique TFTP name and
scratch directory, `issue140-port-smoke-962c7959`, preserving earlier evidence.
The linker entry fix #143 was required: execution must start at `start` to
run the SDK and compatibility initializers before `main`.
