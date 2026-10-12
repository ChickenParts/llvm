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
BUILD=/mnt/build/llvm/next98-compat-issue140-20261012/build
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

## Diagnosing the floating exception

Build a separate diagnostic candidate; do not replace the acceptance
executable:

```sh
ninja -C "$BUILD" nextstep-windowserver-legacy-mach-compat-guest-diagnostic
DIAG="$BUILD/generated/legacy-mach/legacy-mach-port-diagnostic"
sha256sum "$DIAG" "$DIAG.map"
```

This target enables `NEXTSTEP_LEGACY_MACH_DIAGNOSTICS` in the same fixture
source. It writes direct SDK `write(1, ...)` checkpoints at main entry, around
`task_self`, each Mach call and `port_status`, each `printf`, and both
`fflush` calls. The last marker locates the last boundary reached before a
fault. The diagnostic run is not a runtime pass; preserve the existing
acceptance receipt and use a new run-specific observation for any approved
execution.

The state-only follow-up avoids stdio and port calls entirely. It uses a
separate generated startup object with markers around the optional Mach
callback and `_compat_init`, then uses raw `write(1, ...)` calls in `main` to
print the callback pointer, `task_self()`, `PORT_ENABLED`, and each marker as
eight-digit hexadecimal values:

```sh
ninja -C "$BUILD" nextstep-windowserver-legacy-mach-compat-guest-state-diagnostic
STATE="$BUILD/generated/legacy-mach/legacy-mach-port-state-diagnostic"
sha256sum "$STATE" "$STATE.map"
```

This target's first approved guest run printed `task_self=0x00000001`,
`PORT_ENABLED=0x00000000`, and `mach_init_routine=0x050526fa`; all four startup
flags were zero. It then printed its final raw marker and received `Bus error`
with status 138. Those zero flags do not show that the Mach callback branch
skipped `_compat_init`.

Root's inspection of the executable's `LC_UNIXTHREAD` command showed that LLD
set the initial PC to `main` at `0x24a4`, while the CRT `start` symbol is at
`0x2398`. The guest therefore entered `main` directly and bypassed CRT startup,
including `_compat_init`; returning from `main` also bypassed the CRT's `_exit`
path. The initial callback hypothesis is disproven. LLD's NeXT default-entry
selection is being corrected; after that lands, rebuild and run the normal
11-check smoke candidate. Preserve the existing diagnostic receipts and do
not use this state-only candidate to draw conclusions about callback or port
allocation behavior.

The state-only target remains a separate diagnostic artifact and does not
replace or modify the normal smoke executable.
