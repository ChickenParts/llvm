# IA-16 performance measurements

Baseline compiler: `b4b503652280`. Consumer: frozen RIPLey `4e8e426`.
Measurements use the same source, build options, driver and boot images.
Compressed counts are raw DEFLATE, zlib level 9; they do not describe a newly
implemented compressed-ROM loader or physical 8088 timing.

## Issue 68: redundant ES reloads

A late IA16-only pass removes repeated loads of ES from the same unchanged
physical source register within a basic block. Calls, inline assembly, software
interrupts (INT/INT3/INTO), source/segment clobbers and block boundaries invalidate the proof. Removing a
reload also repairs ES dead/kill flags. Both pass managers run the pass after
far-memory pseudo expansion.

At `-Oz`:

| Artifact | Baseline bytes | Optimized bytes | Change |
|---|---:|---:|---:|
| Reduced far-store function | 171 | 159 | -12 |
| INT 15h translation unit | 1,298 | 1,286 | -12 |
| Complete resident | 6,481 | 6,465 | -16 |
| Resident, compressed | 2,751 | 2,751 | 0 |
| DOS executable | 51,460 | 51,252 | -208 |
| DOS executable, compressed | 30,643 | 30,625 | -18 |
| ROM runtime | 38,721 | 38,419 | -302 |
| ROM runtime, compressed | 22,788 | 22,748 | -40 |

The reduced far-store assembly drops from 74 to 68 instructions; the INT 15h
translation unit drops from 448 to 442. The reduced interrupt-forwarding and
pair-arithmetic cases are unchanged. Assembly counts include inline assembly
and exclude labels/directives. These are static counts, not cycle measurements.

Validation passed with the candidate compiler:

- 89 IA16 LLVM backend tests and 89 IA16 Clang tests, including new positive and
  negative MIR tests, liveness repair, calls, clobbers and control-flow joins.
- 49 private-stack runtime lanes covering O0/O2/Oz, tiny/small models,
  ordinary/odd/wrapped incoming stacks, IRET/tail-chain and a negative control.
- Full-width service32 runtime at O0/O2/Oz.
- RIPLey full-register/foreign-stack probe and deliberate failure control;
  DOSBox-X 8086 and 8086-prefetch checks; extended and small virtual-floppy
  netboots; cold ROM DHCP/TFTP boot and ChickenDOS PXEMEM acceptance.

Compiler/MIR cases are checked in under `llvm/test/CodeGen/X86/ia16/`.
Local detailed commands, baseline and optimized objects, JSON measurements,
Ninja builds and boot evidence are under `/mnt/build/llvm/perf-68-70/` and
`/mnt/build/llvm/issue68-validation/`. Consumer gates are the maintained
`check-int15-runtime`, `check-int15-netboot` and `check-rom-netboot` Ninja targets
in the pinned RIPLey tree. The local Ruby runners execute the existing LLVM
private-stack and service32 fixtures without program deadlines.

## Issue 69: service32 snapshots

The service32 bridge borrows AX/BX while constructing the public state, but
leaves CX/DX untouched until storing their input values. Keep five private
full-width snapshots (EAX, EBX, ESI, EDI, EBP) instead of seven, and store
ECX/EDX directly into the public state in the original write order. All seven
architectural live-ins, four editable full-width outputs, SI/DI/BP high halves,
segment registers and the public 28-byte state layout remain unchanged.

This removes two dword saves and two reloads, and reduces every service32
private frame by eight bytes. The Clang pressure regression reserves 92 -> 84
bytes at O0 and 88 -> 80 at O2. The ordinary forwarding reproducer remains
368 text bytes / 156 instructions with a 36-byte local allocation; this change
does not claim an improvement to that path.

Measurements include the issue 68 optimization above, at `-Oz`:

| Artifact | After issue 68 | After service32 change |
|---|---:|---:|
| INT 15h text / static instructions | 1,286 / 442 | 1,266 / 438 |
| Resident raw / compressed bytes | 6,465 / 2,751 | 6,449 / 2,736 |
| DOS executable raw / compressed bytes | 51,252 / 30,625 | 51,236 / 30,612 |
| ROM runtime raw / compressed bytes | 38,419 / 22,748 | 38,403 / 22,722 |

The candidate passed 89 backend and 89 Clang IA16 tests, all 49 private-stack
runtime lanes, service32 O0/O2/Oz execution, RIPLey full-register/foreign-stack
and forced-failure controls, DOSBox-X 8086/8086-prefetch, extended/small floppy
netboots and the cold ROM ChickenDOS PXEMEM gate. Evidence and frozen compiler
binaries use the `service69` tag under the artifact directory above.
