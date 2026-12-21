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

### Ordinary local-state forwarding

For `ia16_intrchain` only, Clang can now reuse the caller's register image when
its pointer is a direct sequence of bitcasts or near-AS0/SS-AS2 casts from a
static AS2 alloca of exactly
20 bytes, aligned to at least two bytes. A separate four-byte SS object holds
the target offset/segment; BX points to that object until the target address
has been pushed. The caller object is never extended to hold those words.
Globals, parameters, GEP/member pointers, far/huge cast chains and unknown
pointers retain generic
staging. No scheduler or public ABI changes are needed.

This removes redundant input/output staging while retaining the existing
8086 register/FLAGS save and restore sequence. At `-Oz`, the reduced forwarding
case changes from 368 bytes / 156 static instructions to 304 / 135, and its
local allocation decreases from 36 to 24 bytes. This operates on the ordinary
caller stack and does not require the private-stack API.

| Artifact | After service32 change | After local forwarding |
|---|---:|---:|
| INT 15h text / static instructions | 1,266 / 438 | 1,196 / 415 |
| Resident raw / compressed bytes | 6,449 / 2,736 | 6,369 / 2,686 |
| DOS executable raw / compressed bytes | 51,236 / 30,612 | 51,044 / 30,438 |
| ROM runtime raw / compressed bytes | 38,403 / 22,722 | 38,263 / 22,625 |

The `forward69` candidate passed 90 backend and 90 Clang IA16 tests, the
49 private-stack lanes, service32 O0/O2/Oz, RIPLey register/foreign-stack and
forced-failure controls, both old-CPU DOSBox-X checks, extended/small floppy
netboot and cold ROM ChickenDOS PXEMEM acceptance. Generated INT15 assembly
uses the separate BX target path, so the consumer tests exercise the new
lowering. This candidate also contains the narrowly gated issue 70 comparison
prototype; that optimization produces identical RIPLey binaries to the
service32-only compiler before this forwarding change.

The final cast-restricted candidate also passes the existing intrchain execution
fixture in plain-local-pointer mode at O0/O2, with DS=3000h, ES=4000h and
SS=2000h, register/FLAGS checks and local guards. Its assembly confirms the
BX-target path. The final candidate passes 91 backend and 90 Clang tests;
its resident, DOS executable and ROM runtime are byte-identical to the
boot-validated `forward69` binaries. Large/compact local objects and explicit
near/far/near casts have checked generic-fallback regressions.

## Issue 70: selected 386 comparison, retained pair arithmetic

Broad GR32 legalization is not a safe one-line register-class change. It would
require auditing call/return lowering, 16-bit addressing and spills, far-pointer
pairs, register aliases/masks and service32 high-half preservation. The tested
add/shift examples already use compact word pairs: at O2/Os/Oz, shift is 18
bytes and add is 17. Illustrative native-dword versions including the DX:AX
return shuffles total 40 bytes instead of 35, before any additional preservation
requirements. Keep the existing pair lowering for these operations.

A narrowly selected compare does save space without allocating a 32-bit GPR.
For IA16+386, an adjacent pair of nonvolatile/non-atomic SS loads can become
`CMP32mi8` when the original address is aligned to four bytes, the immediate is
0..127, the MMO provenance and address tuple match, the loaded values have no
other uses, and only CF-based B/AE SETCC users consume the flags. The proof
rejects other flag consumers, live-out flags, undefined bases/segments,
conflicting instruction metadata and alias/range-tagged MMOs. Appropriate
machine metadata is retained on the new instruction. No data layout, memory
model, external call/return ABI, stack-address width or 8086 output changes.

| Complete C helper | Baseline O0 | Optimized O0 | Baseline O2/Os/Oz | Optimized O2/Os/Oz |
|---|---:|---:|---:|---:|
| Aligned SS `below20` | 32 | 32 | 27 | 21 |
| Reversed `at_least20` control | 37 | 37 | 28 | 28 |

These include prologues/epilogues and instruction prefixes. The isolated C case
uses `-fno-strict-aliasing` because the initial matcher conservatively declines
alias-tagged split loads. A separate MIR case exercises both B and AE consumers;
the reversed high-level `>=` lowering above does not match the selected shape.
The original shift/add cases are unchanged (O0: 26/35 bytes; O2/Os/Oz: 18/17).

RIPLey's register-state ABI provides two-byte alignment, so this combine adds
no consumer size gain. The complete resident, DOS executable and ROM runtime
were byte-identical with and without this compare optimization before the
local-forwarding change. Do not change the state layout to force eligibility.

The final candidate passes 91 IA16 backend and 90 Clang tests. IR/MIR tests
cover 8086/i386 functions, DS/far address spaces, alignment/provenance,
volatile/multi-use loads, flag consumers/live-out, undefined operands and
metadata preservation/rejection. The maintained
`llvm/utils/ia16/compare32-runtime/run.rb` fixture passes at O0/O2/Os/Oz, with
21 calls per lane at SS:fffc, all seven GPR high halves, distinct DS/ES/SS,
SP, source values and memory guards checked. Optimized lanes confirm both
selected `cmpl` instructions; O0 and the reversed comparison remain controls.
Final service32 O0/O2/Oz also passes. The full private-stack and consumer boot
acceptance above remains valid, with byte-identical final consumer images.

## Issue 74: explicit AX/BX-only foreground BIOS calls

The new `__ia16_intcall_axbx(vector, ax, bx)` interface avoids a full input/output
register image when a service needs only AX/BX and the caller discards returned
registers. See [IA16Interrupts.md](IA16Interrupts.md) for its contract and migration.
The existing frame interface retains its complete input/output behavior.

Measurements use a frozen copy of RIPLey's `work/rom-trim` source and identical
NE2000/3C509 driver inputs. The baseline is `898e6f3b4377`; rebuilding with the
independent #75 linker fix produces the identical ROM. This table measures
explicit API adoption, before any #73 byte-packing improvement:

| Artifact at -Oz | Full-frame API bytes | AX/BX API bytes |
|---|---:|---:|
| Reduced teletype function | 156 | 46 |
| Actual `rom_screen_putc` | 170 | 62 |
| Loader text | 6,889 | 6,781 |
| Runtime text | 26,012 | 25,904 |
| Loader image | 7,183 | 7,075 |
| Runtime decoded | 32,871 | 32,763 |
| Runtime stored | 19,195 | 19,180 |
| NE2000 required ROM storage | 31,605 | 31,494 |
| 3C509 required ROM storage | 31,589 | 31,478 |

Both packaged ROM capacities remain 32,768 bytes. Alignment accounts for the
difference between individual component savings and total required storage.
The reduced scalar wrapper's compiler-reported -Oz stack frame is 4 bytes
instead of 24. Including inline-assembly saves, returned-register staging and
the hardware INT frame gives a wrapper peak of 28 instead of 64 bytes. These
counts exclude the caller's return address/arguments and firmware's own stack
use; compiler `.su` output alone omits the inline-assembly pushes.

Execution checks pass at O0/O2/Oz for 8086, i386, and a per-function i386
attribute in an 8086 translation unit. They cover BIOS BP/GPR/segment clobbers,
foreign SS, IF clear/set, cleared live DF, and full used/escaping legacy frames.
The 386 compact cases also check upper callee-saved register halves. A separate
inlining regression prevents word-saving inline assembly from migrating into
a 386 caller, including `alwaysinline`, while retaining same-width inlining.
RIPLey VGA-visible successful boot and all six compressed-loader failure
controls pass with the compact API. Local evidence is under
`/mnt/build/llvm/perf-73-74/`; the consumer's original checkout was not changed.

## Byte packing (#73)

The 8086 selector now recognizes byte/shift-by-eight/OR construction using
byte subregisters, including live computed byte values, ordinary memory loads,
and constant low bytes. The low operand must prove its upper byte is zero;
arbitrary word operands and volatile word accesses retain their semantics.
Volatile/atomic loads stay on the normal load-selection path. IA16's existing
low-byte allocation rule remains intact, so a final CL-to-AH copy remains in
the reduced examples: `pack_bytes` falls from 19 to 13 bytes and `page_color`
from 15 to 12 bytes. These are measured improvements, not the ideal 11/10-byte
sequences proposed in the issue.

The same frozen RIPLey inputs used above give the following measurements.
The final compiler also includes the #76 fix preserving memory operands when
expanding zero/sign-extending byte-load pseudos, discovered during validation.
The middle column retains the original full-frame BIOS API; the last column
also opts into #74's AX/BX API. All sizes are bytes.

| Metric | Original compiler/API | Byte packing and metadata fix | Also AX/BX API |
|---|---:|---:|---:|
| Reduced teletype | 156 | 153 | 43 |
| Loader .text | 6889 | 6889 | 6781 |
| Runtime .text | 26012 | 25979 | 25871 |
| Raw loader | 7183 | 7183 | 7075 |
| Decoded runtime | 32871 | 32839 | 32731 |
| Stored runtime | 19195 | 19177 | 19153 |
| NE2000 required ROM | 31605 | 31587 | 31467 |
| 3C509 required ROM | 31589 | 31571 | 31451 |
| ROM capacity | 32768 | 32768 | 32768 |

`llvm/utils/ia16/byte-pack-runtime/run.rb` checks every byte pair at O0/O2/Os/Oz,
with dirty byte-argument padding and unrelated registers, ordinary and volatile
memory, live computed bytes with additional uses, constants, and a full-word
low operand that must not be truncated. IR and MIR checks cover subregister
selection and volatile access width; the IA16 CodeGen suite also exercises the
existing byte-extension and subregister regressions. QEMU executes the
8086-targeted fixture on its 486 CPU model; the target's instruction-selection
checks separately cover the 8086 instruction floor.

## Checked near epilogue outlining (#337)

For a statically linked 8086 program, the outliner can share identical near
and far return tails, including immediate callee cleanup, among functions in
the same explicit code section. LLD checks the
final segment placement of each jump. Enable the pass at the LTO link with
these `ld.lld` options:

```text
-mllvm -enable-machine-outliner=always -mllvm -x86-ia16-outline-epilogues
```

This is opt-in. Section garbage collection can leave one caller of an outlined
tail, which adds a three-byte jump compared with the original inline tail. If
all callers are collected, the linker can collect the tail too. A caller and
tail placed in different output sections produce a link error.

To permit sharing across several input sections that the linker script puts
in one code output section, add a repeatable option such as
`-mllvm -x86-ia16-outline-section-prefix=.text.kernel.service.` to compilation
or the LTO link. The helper is emitted in `.text.kernel.service.outlined` and
is subject to the same checked relocation. The longest matching prefix wins.
Ordinary functions without explicit sections can opt in with the `.text.`
prefix (with or without function sections); the linker must place
`.text.outlined` with the callers. DOS far default sections can opt in
separately using `.fartext.` when their layout keeps them in one code segment.

ChickenDOS `ff46af78a8c6`, built with LLVM `458ddd23ac6c`, saved 236 bytes of
CORE text (`0xb44a` to `0xb35e`). The outlined build used 75 checked
relocations and passed the DOS list-of-lists guest probe. The largest free
conventional-memory block grew from 446,576 to 447,088 bytes.
