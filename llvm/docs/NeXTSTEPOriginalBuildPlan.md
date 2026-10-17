# NeXTSTEP original-source build expansion

## Current unchanged-source checkpoint (2026-10-15)

The source-integrity rollback through `fd6a3e6e9f42` supersedes the
adapter-dependent acceptance claims below. Those entries describe historical
experiments with modified compiler inputs, not acceptance of unchanged original
sources. Preserving archived files while rewriting staged copies was insufficient.
See `llvm/utils/nextstep/SourceIntegrityAudit.md` and
`llvm/utils/nextstep/SourceIntegrityInventory.md` for the audit and rollback.
Do not restore source/assembly adapters, shadow headers, injected startup code,
or diagnostic suppression to reproduce those results. The authorized Git suffix
in firmware build-number strings remains the sole source-edit exception.

Native compiler fixes #168–#171 and #173–#181, plus native #119 pointer-volatility support,
are integrated through `cea88abe2584`.
The shared compiler at `/mnt/build/llvm/metachicken-llvm` passes all 711
selected regression tests. Private validation passes 694 tests, with 17
AArch64 tests unavailable in that build. Fourteen previously blocked original
WindowServer C units compile
unchanged; all 339 checked staged source/header/assembly inputs match their
original bytes. The complete archive attempt still fails seven object rules
with 16 actual error diagnostics. #167 records genuine missing arguments,
wrong matrix-pointer indirection, fixed/floating coordinate mismatches, and
remaining declared-pointer contracts. A consumed missing return value remains
a runtime defect even where C90 syntax is accepted with a warning. Archive,
full server link, PS.VM generation and guest acceptance are separate gates;
none is inferred from the fourteen successful object compilations.

The native assembler now compiles all five formerly blocked original firmware
assembly inputs: sacrt0, MemoryTest, POTUtils, fpu_utils and RELEASE040 locore.
The final batch adds MOVEC/USP, Sun dynamic bitfields and immediate `:l`
annotations with encoding, relocation, CPU and rejection tests. The complete
firmware C/assembly build now compiles all original inputs, including the seven
C object failures cleared by default-off `-fgnu-knr-calls`. This firmware-only
qualification preserves default promotions for visible K&R definitions while
keeping real and inherited prototypes strict. It reproduces the archived
cc-31.1 (GCC 1.36-based) frontend policy; mismatched calls remain potentially
undefined in ISO C, and no missing argument is repaired.

All 60 firmware compiler inputs pass identity checks; maintained helper tests
pass. The default-off C/Objective-C `-fkeep-static-functions` option now keeps
the original unused static inline-assembly carrier and its assembly-only helper
dependencies through optimization. No `-femit-all-decls`, source rewriting,
attribute injection or assembly-symbol parsing is required.

The qualified O1 profile adds `-fno-inline`: original boot and diagnostics link
and pass MH_PRELOAD checks with 57344-byte payloads. Adding the default-off
`-fgnu-volatile-pointer-accesses` mode qualifies original MMIO accesses (#119)
without modifying source types, headers or ABI. RELEASE040 allocates 106064 of
131072 bytes, packages as a raw 131072-byte `mon.bin`, and passes unchanged
reset/CRC/capacity gates. The prior #180/#181 size evidence is preserved.

Fresh stock controls pass POST and boot on both RTC models. Both shared
source-ROM candidates boot the original disk to interactive root shells and
execute the marker command. MC68HC68T1 also passes full POST; MCS1850 retains
RTC error 91 in reopened #125 before successful explicit boot. Original source,
ROM, QEMU device widths and guest state were not patched. The original disk's
bootloader/kernel/userspace are executed; this does not accept a rebuilt OS,
new standalone bootloader runtime, WindowServer or desktop. See
`llvm/docs/NeXTSTEPVolatilePointerAcceptance.md`. Evidence and new frozen bundle:
`/mnt/build/llvm/next119-volatile-pointers-20261015/` (`shared-receipt.json`,
`RESULT.json`, `qualified-cea88abe2584/`). `.prom`/`.srec` remain S-record text.

Fresh unchanged-source standalone runtime acceptance passes network startup and
original Mach 2.2 handoff under both stock and source-built ROMs. The 2026-10-17
source-ROM follow-up uses original console `b en -as`, then `sd0` at the root
prompt, and reaches an interactive original disk-root shell. The marker echo
and `pwd` succeed. Exact acknowledged image prefixes cover both loadable
segments; peer checks pass 12 runs / 1483 assertions. See
[NeXTSTEPStandaloneNativeAcceptance.md](NeXTSTEPStandaloneNativeAcceptance.md).
This accepts the rebuilt ROM/standalone with a retained kernel and userspace,
not a source-built kernel, full userspace compatibility or complete OS.

The Mach kernel project inventories 809 unchanged inputs and compiles the
original checksum object. Its original M68k configuration tool now also builds,
links and executes in the original guest. Installed original yacc/lex generate
unmodified parser/scanner C; the SDK's existing BSD environment supplies the
historical sprintf interface. Original doconf plus LLVM-built config generate
73 RELEASE outputs, including 70 headers and ioconf.c. All 21 staged original
generator inputs remain byte-identical. Modern Bison/byacc/Flex and native-host
failures are preserved as diagnostic experiments, not patched around. See
[NeXTSTEPMachConfigurationAcceptance.md](NeXTSTEPMachConfigurationAcceptance.md).
Kernel object-graph consumption, MIG, target offsets, FPSP, full link and boot
remain unaccepted.

The actual generated RELEASE graph now compiles 239/250 original C files and
1/3 selected assembly files at O0. All 809 source identities and configuration
hashes match; no SDK Mach headers or source adapters fill missing inputs.
Remaining syntax and call contracts are #184/#185/#187; two MIG include closures
remain under #97. Generated ioconf.c also fails: #186 isolates the original
generator's dependence on argument evaluation order. The previous configuration
report accepts process execution/output generation only, not valid generated C.
See [NeXTSTEPMachReleaseCompileAcceptance.md](NeXTSTEPMachReleaseCompileAcceptance.md).

The explicit, default-off `-fgnu-incomplete-extern-arrays` option now accepts
the two unused extern-array declarations in original standalone and ROM en.c.
Archived GNU frontend code establishes this historical behavior. The extension
keeps the incomplete record identity and does not invent storage or element
layout; initializer/storage/index/sizeof restrictions, default behavior, C++
behavior and PCH language-option compatibility are covered by tests. Both
original objects pass source-hash and unused-symbol checks. Shared acceptance
evidence: `/mnt/build/llvm/next178-incomplete-extern-20261015/shared-receipt.json`.

The fresh strict O0 utility attempt links echo, wc, diffh, tbl, head, sort,
uniq and tee against the existing SDK (29 original C inputs). This is
build/link acceptance only; no new guest execution was performed. Diff, cat,
compress, dc and original libdb remain blocked by missing SDK
declarations/headers and incompatible
declared types. Libdb staging identity and original generator-recipe checks
pass. The exact original MIG/RPCGEN executables remain unprovisioned; the
generated-libc target continues to fail explicitly rather than substituting
another generator or editing its outputs.

Current compiler/WindowServer evidence:
`/mnt/build/llvm/next-source-qualification-20261014/shared-receipt.json`.
The utility rebuild and configuration are recorded under
`/mnt/build/llvm/next-original-followup-20261015/`; `receipt.json` pins the
compiler, original C inputs, eight executables and failed aggregate build log
(nine failed object rules, 33 error diagnostics).
Unchanged runtime/SDK closure (#140), event ABI (#147), coroutine stream
ownership (#152), and the full-system inventory (#97) remain open.

The available Mach 2.2 `mk-108.28` `/sdmach` does not supply the older
event ABI required by PS45.8. Independent disassembly confirms full-request
`EVIOST=0x20006546` dispatch, rejection of the old `0x80046546`, a 3274-byte
folded event-global record and queue offset 74. Both this kernel and the
installed `mk-149.22.3` therefore conflict with the original header's queue
offset 24 and separate event-variable record. A matching old runtime remains
unprovisioned; changing compiler code cannot repair that boundary. Binary
identities, dispatch/layout evidence and the bounded local-media inventory
are preserved in `/mnt/build/llvm/next-runtime-inventory-20261015/`.

## Historical adapted-source #82 checkpoint (2026-10-12)

The complete original PROF package is now built, installed, driver-linked and
accepted for bounded guest execution with shared compiler `0f8bb3a3ce89`.
All seven project pools supply 643 original objects; the original checked-in
219-name `IND_LIST` yields an indexed 862-member `libsys_p.a`. The normal
`clang -pg` executable exits zero, its independent output verifier and saved
recheck exit zero, and the missing-file negative check exits one. Read-only
guest extraction confirms both executable hashes and identical saved/current
profiling output. The maintained Ninja output gate passes with four valid
count-one arcs. Details and reproducible targets are in
`NeXTSTEPProfilingComponentsAcceptance.md`; frozen guest evidence lives in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-full-prof-20261012/`.

Remaining #82 work is broader original libc/component, utility/library and
Objective-C behavior beyond the bounded fixtures. Complete API coverage is
not inferred from archive membership or this profiling run. Source-built ROM
and OS acceptance retain their separate gates below and in #97/#98.

## Earlier libc and firmware checkpoints (2026-10-11)

The original STD `libc_static.a` and Bourne shell now build and link through the
maintained CMake/Ninja overlay. On canonical/shared compiler `d4a79de91146`,
the focused compiler suite passes 291/291 tests and the shared regression batch
passes 457/457. Fresh O0 and O1 overlay builds each complete 462 Ninja actions
successfully; the archive receipt records 546 object members, 204 derived
`N_INDR` aliases, and all 141 required ANSI declaration references. The shell
link uses translated original CRT0 and queried compiler builtins, with no
undefined symbols, SDK `libsys_s.a` import, or FVMLIB load command; the Mach-O
entry PC is checked against `start`. Rebuilt O0 and O1 shells each pass all 16
guest checks with zero failures and exit status zero. Evidence is frozen under
`guest-runs/next82-full-libc-acceptance-20261010` in
`/mnt/build/llvm/nextstep-bringup`; its input receipt pins both candidate binary
hashes. A bounded gprof runtime path now has maintained GCRT0, uninstrumented
PROF gmon, `-pg` caller, static link, and guest-output validation targets. The
O1 startup/runtime target passed its 431 Ninja actions and the GCRT0 and gmon
object gates preserve the post-`IND_LIST` startup and original `gmon.ex`/A6
frame contracts. On shared compiler checkpoint `b21ab4fb12fe`, the caller gate
confirms cc1 receives `-pg`, emits three bare `mcount` relocations, and
preserves three A6 frame prologues. The O1 bounded static PROF executable links
with translated GCRT0, uninstrumented gmon, the instrumented caller, the STD
archive, and queried compiler builtins; its entry/map/no-dynamic-import gate
passes. The separate `nextstep-original-libc-prof-gmon-output-probe` target
uses normal translated CRT0 to read a prior guest run's `gmon.out`, report its
text range and validated raw-arc count over serial, and leave the profiler
output intact. The root-owned O1 guest run passes both executables
and the saved-file recheck: `prof_status=0`, `gmon_status=0`, and
`saved_gmon_status=0`; the missing-default-file negative probe exits 1. The
verifier reports `low=0x0000240c`, `high=0x000129cc`, three complete nonzero
in-range arcs, and first count 1. Evidence is pinned in
`/mnt/build/llvm/next82-batch-20261011/profile-acceptance.json`, with captures
in `profile-result.png` and `profile-saved-result.png`. Broad per-group PROF C
archives and component runtime coverage remain open. Original archives and SDK inputs remain read-only;
compatibility changes are guarded build-tree adapters. The separate RELEASE040 ROM path is not part of this libc/shell acceptance.

The ROM C checkpoint now compiles all seven previously failing RELEASE040 C
objects. Pinned adapters preserve GNU cast-lvalue pointer increments, translate
inline assembler register/mask spelling, and stage the historical spl header with
16-bit status-register results and explicit memory/condition-code barriers.
The combined firmware suite passes 82 tests (387 assertions), including native copy/stride
behavior and actual M68040 status-register object/disassembly checks. The
original ROM libc assembly is integrated, retaining all 245 source instructions
and 11 global definitions. MemoryTest now assembles after the recent M68k MC
work. The four-unit pinned assembly adapter and Ninja staging are integrated. With
hardware FPU features enabled for assembly (C retains its soft-float ABI),
MemoryTest, POTUtils, fpu_utils and locore now assemble with the shared compiler
at 1d5e90a8ed2e. All 34 RELEASE040 source objects compile at O0 and O1. The
integrated integer, FADD/FSUB, OR, MOVES and bitfield batches pass all 437 M68k
MC, Mach-O MC and M68k CodeGen regression tests. No assembly substitutions
are used for these instruction forms.

The actual monitor now links with no undefined symbols at O0 and O1. The link
explicitly consumes the source-built original memcpy object and the compiler's
maintained compiler-rt archive. A pinned output-only adapter moves the five
original interrupt assembly blocks from unused static `intrSetUp` to file scope
and retains their original C callees. The MOVEM/JSR/MOVEM/RTE sequences are
preserved; no replacement handlers or original archive edits are used.
Independent integrated helper validation passes 85 tests with 448 assertions.

The monitor's raw Mach-O file is 166,440 bytes at O0 and 144,176 bytes at O1.
The corrected gate measures PROM-loadable segment allocation, including BSS;
known nonloaded LINKEDIT metadata is reported separately. That checkpoint retained the
65,536-byte budget and the separate 128 KB physical PROM-image bound. O0
allocates 150,176 bytes; O1 allocates 128,688 bytes. Both exceeded that historical
64 KB guard. RELEASE040's active MEGABIT
configuration was subsequently established as a 128 KB capacity under #116;
the actual O1 package and interactive monitor startup now pass. The guarded volatile DMA CSR adapter resolves the SCC fault from #119.
Fresh O1 guest validation reaches the RTC POST failure 0x91 (#125); explicit
disk boot reaches a SCSI message 2 reset loop (#126). Full POST and boot remain open. See
[the current capacity and startup acceptance](NeXTSTEPROMCapacityAcceptance.md).
The checked-in [RELEASE040 ROM size audit](NeXTSTEPROMSizeAudit.md) records the
historical `-O` recipe, exact O1 section accounting, largest original object
contributors and a bounded codegen investigation plan. It does not attribute
the full historical gap to an unverified compiler defect or accept a monitor
image.
The bounded [signed remainder codegen probe](NeXTSTEPODRemainderCodegenProbe.md)
records two `___modsi3` relocations in the frozen O1 optical-disk driver and a
small M68040 quotient/remainder-pair lowering opportunity. It does not account
for the full ROM size gap or change the maintained profile.
The correction and synthetic package probe pass 91 helper tests with 476
assertions. At that earlier checkpoint no actual monitor package or ROM boot
was accepted.
The later #116/#117 package and interactive-startup results are recorded in the
capacity acceptance above; they do not establish full POST or kernel boot.
Native Ruby PROM packaging, S-record and CRC stages pass independent checks on
a synthetic cross-linked fixture. Monitor linking, packaging its actual image,
and boot/device execution remain required before #82 can close. Evidence:
nextstep-bringup/next82-rom-20261006 and next82-rom-package-20261006 under
/mnt/build/llvm.

Standalone boot and diagnostics preserve the historical build number 108 and
append the full maintained-overlay Git revision in generated version sources.
The original archives remain unchanged. A disposable guest at overlay revision
9a72cd6e5c2d loaded boot's version bytes exactly as linked; this accepts identity
and startup only. The ROM's first-stage TFTP load can jump after the loadable
segments arrive, before the file's final ACK, so it does not establish full-file
transfer acceptance.

The maintained firmware profile accepts O0 (default) and O1. Both compile every
recipe unit and link the standalone images. The O1 failure in
[#112](https://github.com/ChickenParts/llvm/issues/112) was an M68k compiler bug:
MOVEA.W sign-extended the unsigned structure offset 51674, corrupting the
Ethernet transmit-buffer pointer. Commit `9a56f351eb9d` restricts short address
immediates to signed 16-bit values. The shared compiler passes all 439 M68k and
Mach-O regression tests. A fresh normal-driver O1 boot reaches the unchanged
Mach2.2 mk108.28 kernel, device initialization, and `root on en0`. This accepts
kernel handoff, not full-file EOF transfer or userspace boot. Frozen evidence:
`guest-runs/next112-o1-fixed-20261007` under `/mnt/build/llvm/nextstep-bringup`.
The original failure capture remains in `guest-runs/next82-o1-handoff-20261007`.

The second-stage standalone client
 sends an all-zero BOOTP vendor field, unlike
the ROM's NeXT/version-1/opcode-0 request. The initial test peer rejects it;
the maintained two-stage peer now accepts the standalone protocol after the
ROM has acknowledged the first image's loadable bytes. It also handles the standalone client's empty
filename, server-selected kernel confirmation and retransmissions. Its twelve
protocol fixtures pass 1,483 assertions. Appending a disk path to the ROM command did
not pass that path to the loaded standalone stage.

A read-only extraction from the pinned next-old.img independently confirms that
its /mach_kernel is MH_EXECUTE (SHA-256
5e226380df0ba887f2308c3103f24199489c46d5110d568f933eddac28fc58a4),
which the mk-108.1 standalone loader does not accept. The same disk contains
/sdmach, an unmodified MH_PRELOAD NeXT Mach 2.2 mk-108.28 kernel (SHA-256
77f92252faf0409bc42999ddb58af6b04512348d5949b51c960672cbb2eb274d).
Its first two segments provide 638,544 contiguous loadable bytes at 0x04000000,
matching that loader's format contract. This provides a genuine kernel-handoff
candidate without changing binary headers. A fresh pinned disposable guest
executed the source-built standalone boot, loaded that unchanged kernel and
reached its Mach 2.2 banner, device initialization and network-root configuration
prompt. The packet capture records kernel ACK 1,249 (639,488 file bytes), which
covers the loadable file end at 639,136; the next server block is unacknowledged.
The original client copies full 512-byte blocks, so this is loadable-segment
handoff acceptance rather than full-file EOF acceptance. After kernel startup,
TEXT matches the image exactly outside its 4,096-byte interrupt stack; DATA
contains initialization mutations. No debugger intervention was used. This is
not acceptance of the installed NeXTSTEP 3.1 kernel, disk-root startup or
userspace. Evidence: nextstep-bringup/next82-kernel-contract-20261007 and
guest-runs/next82-two-stage-20261007 under /mnt/build/llvm/nextstep-bringup.
A second fresh guest using the maintained peer and source-built boot at compiler
revision 0f5b3f0dcdbf reaches the same kernel banner, device initialization and
network-root prompt. Its capture contains 2,897 frames and records first-stage
ACK 178 and kernel ACK 1,249. This confirms the maintained peer's live handoff;
no fresh memory comparison or full-file EOF is claimed for this run. Evidence:
guest-runs/next82-peer-fixed-20261007, including the immutable boot image,
packet capture, screenshot and handoff receipt.


Original libc/gen passes its 16-check guest fixture at O0 and O1 through the
maintained component target. The AWK overlay now runs the archived native host
generators and preserves its exact eight CFILES plus three generated units;
all eleven units now compile and link at O0 and O1 with debug information
and no legacy diagnostic demotions. Guarded declarations and modern Flex
input/start-state adapters preserve the original input manifest and stdin
ownership. The maintained guest fixture passes all ten checks at O0 and O1.
The former O1 anchored-regex fault is resolved by #108, which preserves byte
extension instead of incorrectly folding it into a long memory copy.
Debug-enabled AWK assembly no longer hits #102. The scoped Mach-O LEB fix,
indexed-operand fixes (#103/#104), and the M68k address-register zero-extension
fix (#106) are integrated and available in the shared compiler; the combined
shared regression batch, including #105, #107 and #108, passes 425/425 checks.
Impossible native-NOP padding now produces a diagnostic instead of hanging.
Intentional register-allocation cutoffs preserve pending debug locations without
weakening the complete-pipeline assertion. Broader debug validation passes 195
checks with four unsupported cases after rebuilding the shared llvm-dwarfdump;
44 alignment/NOP checks on other supported targets also pass. The final shared
compiler rebuild retains all ten O1 AWK guest checks with status zero.

The maintained syscall targets now archive all 127 original assembly units in
both STD and PROF profiles. The STD guest fixture passes eleven checks at O1,
including file roundtrip and errno handling, with link-map attribution to the
original archive. PROF archive generation does not establish profiling-runtime
acceptance. All twelve original utilities pass the maintained guest bundle at O1
with explicit legacy diagnostic demotions; strict failures remain recorded.
These executables retain the original SDK runtime. The original static libc and
O0/O1 shell guest gates now pass; PROF runtime and broader component runtime
coverage remain open. The original AWK O1 fixture is now accepted. The
maintained libdb smoke fixture passes at O0 and O1 against the exact original
eleven-member archive; this is bounded API and
reopen/split-workload acceptance, not complete libdb validation. The clean O1
image passes with its original signed-hash implementation, so no hash workaround
is included. Source review separately identified signed-overflow and depth-zero
shift concerns in the historical hash routine; track those as source-level
compatibility questions if broader workloads expose them.

## Original static libc and Bourne shell contract inventory

The archived `libc-34.1/Makefile` visits `usr.include`, `libc`, then `libcs`.
Inside `libc`, `MACHINE=next` and the historical static-library subdirectory
order is `ansi des gen inet net ns stdio next/gen next/compat-4.1 next/net
next/stdio next/sys next/ansi compat-4.1 compat-sys5 gnu rpc yp netinfo mach
threads internat` (22 groups). The root Makefile builds STD and PROF. For each
profile, it builds each subdirectory archive and extracts its members into the
profile object directory (`ARFLAGS=x`). Only STD becomes `libc.a`: the historical
`lorder | tsort` rule creates the temporary archive, `IND_LIST` drives `indr`,
and `ranlib -s` finishes it. `IND_LIST` is derived by partially linking
`ANSI_TEST.c`, the
temporary archive, and `next/csu/crt0.o`. Installation renames `libc.a` to
`libc_static.a`; `next/csu` installs the startup object separately.

The earlier component-only ledger counted 372 direct C source units in the
listed recipes; that subtotal did not include the later NetInfo, Mach, and
threads work. The maintained aggregate now verifies all 22 original groups
and their exact archive membership. The original component recipes include
`libc/ansi` (42), `libc/des` (2), `libc/gen` (71),
`libc/inet` (6), `libc/net` (19), `libc/ns` (2), `libc/stdio` (38),
`libc/next/gen` (14), `libc/next/stdio` (1), `libc/next/ansi` (1),
`libc/next/sys` (4), `libc/compat-4.1` (12), `libc/compat-sys5` (14),
`libc/gnu` (27), `libc/rpc` (46), `libc/yp` (12), and `libc/internat` (18).
The seven newly covered C groups pin each original Makefile SHA-256 and ordered
`CFILES` recipe in `libc-static-c-recipes.txt`; configuration checks the CMake
source list against that recipe, and the post-build check verifies ordered
archive members. The twelve guarded staged C compatibility outputs have
separate fixed output hashes in their adapter test, independent of the
helper's receipt. The ANSI test unit has one output-only declaration repair:
its extern volatile int errno conflicts with the earlier archived header's
extern int errno under Clang, so the staged copy keeps the already-declared
nonvolatile type. For `libc/next/gen`, output-only SDK include aliases cover
the old `sys/machine.h`, `vm/vm_prot.h`, `machine/thread_status.h`,
`nextdev/disk.h`, and `kern/mach_*` include paths. A target-local staged
`libc.h` copy removes the conflicting `volatile` qualifier from its `abort`
declaration, and staged `gmon.c` matches the public `getsectbyname` prototype
and rewrites three frame-pointer loads to current M68k inline-assembly syntax.
GNU binutils 2.45 and LLVM MC assemble those loads to identical M68040 bytes
`2056 2068 0004 206e 0004`. The two GNU double-to-integer helpers' exact
`fmove.l %fpcr`, `fmove.d` memory-to-`%fp0`, and `fmove.l %fp0` forms also
assemble with GNU as 2.45 `-m68040` and LLVM MC `-mcpu=M68040`; runtime use
still requires a 68040 FPU or the platform's FPU-emulation path.

The separate `libc/next/sys` STD and PROF archives contain all 127 original
assembly files. An additional output-only LLVM MC target builds 35 STD assembly
units in the original order from `next/gen` (21), `next/ansi` (9),
`next/compat-4.1` (1), and `next/net` (4). It pins those four Makefiles and all
35 source files, compares translated global definitions with the assembled
objects, and checks each group archive's member order. This supplies the
assembly units still needed by the STD static library. Those PROF assembly
component archives remain distinct from the separate gprof runtime fixture.
The historical `cframe.h` macro expands `#name##mcountvar` into a quoted
assembler operand under modern GCC-compatible preprocessing, and the installed
GNU M68k assembler rejects that operand. The root libc Makefile combines only
STD into `libc.a`; the NeXTSTEP driver contract selects `gcrt0.o` and
`-lsys_p` for `-pg`, not a synthesized `libc_p.a`. The bounded fixture uses the
original translated GCRT0, uninstrumented PROF gmon object, rebuilt STD archive,
and compiler builtins. Its O1 caller and static link gates pass on shared
compiler checkpoint `b21ab4fb12fe`; the root-owned guest run and saved-file
recheck pass with three complete nonzero in-range arcs. Full PROF archives and
`libsys_p.a` remain outside this bounded acceptance.

The extra-assembly receipt records the resolved tool paths, full version output
and executable SHA-256 for Clang, `llvm-mc`, `llvm-objdump`, `llvm-nm`, and
`llvm-ar`; it also records the target, sysroot, CPU, preprocessing and assembly
flags, and include search order. Every preprocessed source's compiler depfile
inputs are hashed individually. The aggregate Ninja depfile tracks those
archived and SDK headers for incremental rebuilds.

`libc/netinfo` now builds the archived 29-entry `CFILES` recipe (27 distinct
objects), including the original RPCGEN and MIG outputs. `libc/mach` builds all
16 C files, including six MIG interface outputs from the archived `make
interface` recipes. Both Makefile SHA-256 values, expanded source order and
post-build archive member order are checked. The host RPCGEN and MIG tools are
built in the build output tree from pinned archived inputs; receipts pin their
source and SDK inputs, tool hashes and versions, generated commands, and 41
generated or compatibility-header output hashes. A compile-only staged include
overlay adapts declaration mismatches between this archived code and the
current SDK without editing archived sources or SDK headers. Because the
archived MIG generator runs on the native host, its guarded adapter pins Mach
IPC wire sizes to the 32-bit NeXT m68k ABI: a 24-byte header, 4-byte short
type, 12-byte long type, and 4-byte out-of-line pointer. A target-compiled
layout fixture checks these structures and the 48-byte `task_threads` reply,
while the generated-source checker validates MIG's literal against the pinned
out-of-line `thread_array_t` definition. The Ninja target
`nextstep-test-original-libc-generated` builds both components and checks the
generated-source receipt and target ABI layout at O0 and O1.

`LibcArchiveTargets.cmake` now provides `nextstep-original-libc-static-archive`
and the imported consumer target `next_original_libc_static`. Its manifest
pins the ordered CFILES/SFILES and Makefile hashes for all 22 original groups,
plus the archived `lorder`, `tsort`, `indr`, and `vers_string` implementation
sources. A staged `libc_vers.c` preserves `vers_string -l libc` and contributes
the historical `libc_vers.o` lorder node. The builder validates each component
archive's exact member list, applies the
historical extraction order and overwrite behavior, ports the BSD lorder/tsort
rules, derives `IND_LIST` through an `ld64.lld -r` link of original `crt0.o`,
`ANSI_TEST.o`, and the temporary archive, then constructs and prepends Mach-O
`N_INDR` aliases. The receipt records group/input hashes, collision ownership,
the lorder graph/order, indirection list, and tool provenance. The historical
optional `libcsave/gnusoftfloat.o` copy is explicitly reported absent. The
native-static archive is built at `$BUILD/lib/libc_static.a` and consumed by
the native-static shell link below. The fresh canonical compiler integration
passed the O0/O1 build, link, and shell guest gates. Each guest run passes 16
checks with status zero; evidence is frozen under
`guest-runs/next82-full-libc-acceptance-20261010` in
`/mnt/build/llvm/nextstep-bringup`. The corresponding O0/O1 build logs and
shared regression log are `root-o0-compiler122-source-rebuild.log`,
`root-o1-compiler122-source-rebuild.log`, and `shared122-regressions.log` under
`/mnt/build/llvm/next82-batch-review-20261010`.

The aggregate includes the 12 C and two assembly files in `threads`, plus
`mach_traps.s`. The thread recipe runs the archived `cthread_inline` wrapper
over compiler-generated assembly; the thread and Mach-traps component targets
feed the combined archive. The staged `ur_cthread_self` adapter restores the
historical return value after its inline trap sequence, with the original source
unchanged. The root historical recipe also attempts to copy
`../save/gnusoftfloat.o` before creating the temporary archive, but ignores
failure; the optional `libcsave` input is absent from this source archive and
must be recorded as absent rather than invented. The combined archive receipt
records that optional input as absent.

The complete ordered STD archive and shell link pass fresh O0 and O1 builds on
the canonical compiler. The archive preserves the original members and
source-derived order, with the generated aliases required by the original
`indr` contract. The shell link uses `-nostdlib`, translated original CRT0,
`libc_static.a`, and the selected toolchain's compiler-builtins archive; it does
not import SDK `libsys_s.a`. Post-link checks reject undefined symbols and
FVMLIB commands and require `LC_UNIXTHREAD` to enter at `start`. The rebuilt O0
and O1 shells each pass 16/16 guest checks with status zero. Earlier diagnostic
PC/loop probes are not part of this acceptance. No broader component-runtime or
PROF-runtime acceptance is implied. The original
source archive and SDK remain unchanged, and bounded adapters operate only on
build-tree outputs.

The six original inet routines now have O0 and O1 guest acceptance. Both
SDK-linked fixtures pass all 18 parsing, formatting, invalid-input and
classful host/network-part checks with exit status zero. Independent recipe,
archive-order, format and six-member link-map checks also pass. Evidence:
guest-runs/next82-inet-20261007 under /mnt/build/llvm/nextstep-bringup.

The original DES (`des_crypt.c`, `des_soft.c`) and Xerox NS
(`ns_addr.c`, `ns_ntoa.c`) components now have separate O0 and O1 archive and
SDK-linked fixture targets. Archive checks pin each original Makefile's exact
two-member order; the DES table include remains part of `des_soft.c`, and NS
uses the matching original `NeXTMach/mk-108.1/netns/ns.h`. The fixtures cover
the original 7-bit DES parity-table behavior, standard ECB/CBC vectors with
their respective keys, software fallback and bad lengths, plus NS
decimal/dotted/colon parsing, socket conversion, byte layout, and formatting.
The link checker ties each required symbol's link-map object index to its
expected archive member; its tests accept the current maps and reject SDK
ownership or a wrong component member. The first guest run accepted both NS
profiles at 16 checks each. The initial DES fixture failed five checks because
it ran the original 7-bit `des_setparity` table on the full-width ECB key and
reused that key for a CBC vector with a different published key. The fixture
now keeps both vector keys intact; Ruby OpenSSL's legacy provider confirms the
hardcoded ECB and CBC outputs. Further guest failures isolated two archived
`des_soft.c` defects: round outputs passed by value and table 2 indexing byte 0.
The guarded build-output adapter repairs these while pinning all six original
inputs and preserving them unchanged. Its 25 staging checks pass, along with
14 archive checks and six ownership checks in both profiles. A fresh guest now
passes NS 16 checks and DES 17 checks at O0 and O1, each with status zero.
Accepted evidence is frozen in `guest-runs/next82-ns-des-adapted-20261007`
under `/mnt/build/llvm/nextstep-bringup`; the guest was stopped cleanly.
Failed-run evidence remains under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-ns-des-20261007/`. These
component archives do not establish the combined `libc_static.a`.

The archived `sgcmds-18/bin/sh/Makefile` lists 31 C files in this order:
`setbrk.c blok.c stak.c cmd.c fault.c main.c word.c string.c name.c args.c
xec.c service.c error.c io.c print.c macro.c expand.c ctype.c msg.c test.c
defs.c hash.c hashserv.c pwd.c func.c jobs.c homedir.c echo.c ulimit.c malloc.c
calloc.c`. It defines `NeXT_MOD`, `__STRICT_BSD__`, `NICE`, `NICEVAL=4`, `JOBS`,
`BERKELEY`, `BRL`, `TILDE_SUB`, and `MACH`; uses `-O -g -fwritable-strings`;
and links `-lcrt0.o`, the shell objects and `vers.o`, then only `-lc_static`.
Its Makefile explicitly forbids linking the shared `libsys` because its memory
allocation behavior is incompatible with the shell. The current SDK has
`/usr/lib/crt0.o` and `libsys_s.a` but no `libc_static.a`; neither substitutes
for the original static outputs.

The matching original startup target preprocesses `libc/next/csu/crt0.s` with
`-DCRT0 -DASSEMBLER`, assembles it, then relocatably combines it with
`init_shlibs.o`. The startup initializes `environ`, `NXArgc`, and `NXArgv`, calls
`__init_shlibs`, conditionally calls the Mach and cthread initialization hooks
and `__objcInit`, clears errno, calls `main`, and exits with its result.
`init_shlibs.c` walks the `__fvmlib_init0` to `__fvmlib_init1` table; `crt0.s`
provides those boundaries as special sections. `make_initsyms.c` is present in
the archived file inventory but is not in the current `next/csu/Makefile`
`OBJS` or `crt0.o` recipe. The maintained
`next/csu` startup-object target supplies section and symbol checks. It is a
prerequisite checkpoint; the combined archive and native-static shell targets
below add the separate archive, final-link, and guest checks.

The maintained overlay now has separate `nextstep-original-libc-csu-objects`
and `nextstep-original-libc-csu` Ninja targets. The first pins the original
Makefile and inputs, preprocesses `crt0.s` with the historical defines,
assembles the output-only Motorola translation, compiles `init_shlibs.c` with
the overlay's M68040 common soft-float policy, and checks the M68k object type,
section sizes, startup globals, and FVMLIB boundaries. Its adapter tests pass.
The startup text section retains the original 2-byte alignment, and the data
section retains its natural 4-byte alignment for the 32-bit globals. The
output-only adapter keeps `.even` at 2-byte alignment in text and emits
`.balign 4` for data; this adds no payload bytes at the original data address.
The shared compiler at 1d5e90a8ed2e now assembles and disassembles the original
`asl.l #2, %d0`. The object target passes with the shared compiler's default
tools: 116-byte startup text, 12-byte data, FVMLIB boundaries and symbol
contracts are checked. The six adapter/gate tests pass ten assertions. No
instruction substitution is used.

The combine gate now passes with the shared linker at a7ee60c0b9f5. It emits
a genuine MH_OBJECT from the two original startup inputs, preserving COMMONs,
undefined references, local/external relocations, sections and FVMLIB
boundaries. The gate subsequently links that combined object into a static
executable with only generated main/exit fixture stubs. Five independent
linker regressions cover repeated partial linking, section remapping, COMMON
and private-extern resolution, undefined references and unsupported inputs.
[#111](https://github.com/ChickenParts/llvm/issues/111) is closed. This accepts
bounded regular-section M68k NeXT partial linking; historical scattered inputs
and other architectures remain unsupported. The complete `libc_static.a` and
both O0 and O1 Bourne shell guest runs are covered by the separate #82 gates
below; PROF and broader runtime acceptance remain open.

The wider candidate Mach-O suite passed 400 tests with three unsupported cases
and two baseline failures. Refreshing the shared opt/as/dis/readobj targets
resolved the ThinLTO suffix failure. The remaining m68k-static test has stale
branch-width and supported-output diagnostic expectations; its test correction
is being validated separately. Root original-CSU combine/final-link checks
pass with the maintained shared linker. Evidence:
next82-kernel-contract-20261007/shared-relocatable-csu-validation.log.

## Standalone instruction completion (#100)

Implement the original startup/libc instruction forms in three independent
groups: privileged VBR/USP transfers and PEA; quick arithmetic, CMPM, CMPA,
EXTB and TST; and DBcc plus PC-indexed JMP. Keep USP distinct from SP and
preserve the original source inventory, including postincrement TST and
address-register MOVEC. Each group needs independent encoding expectations,
decoder checks and applicable operand/CPU restrictions.

Validate the combined changes in the existing private compiler build first.
Run M68k MC regression coverage, then assemble complete original sacrt0.s,
misc.s and next/libc.s through the maintained firmware Ninja project. Attempt
libsa, boot and diagnostics without instruction substitutions. Record any
new link or runtime blockers separately; successful assembly is not boot
acceptance. Review and push tested commits, integrate by rebase, then update
the shared compiler incrementally and repeat the standalone checks.

The completed instruction slice passes 184 M68k MC RUN checks, 210 M68k
code-generation RUN checks, and 40 firmware helper tests. All three original
standalone assembly units compile at M68040, and libsa contains its complete
19-member source manifest. All three indexed copy-loop jumps retain their
original four-byte encoding. Signed displacement checks also exposed and
repaired BSR relaxation, including CPU limits and unresolved relocations.
The register-mask parser is also checked with assertions enabled: single
VBR/USP operands bypass mask shifts, and special or reversed register ranges
are rejected before calculating mask bits.

Boot and diagnostics link with original memcpy and driver-queried compiler-rt
builtins, retain fixed-address MH_PRELOAD layout, and have no undefined symbols.
Direct ROM network loading in the pinned disposable M68040 guest independently
matches each image's entire 81,920-byte TEXT segment. The original boot image
prints its startup message and returns to the ROM on a handled second-stage
read failure. Diagnostics executes its original main and trap #13 return path.
These were bounded startup/return checks. The later two-stage test accepts
handoff to the unchanged Mach 2.2 kernel through network-root configuration;
disk-root/userspace boot and the installed NeXTSTEP 3.1 kernel remain unaccepted.
The source-built ROM subsequently reached an interactive monitor, with full
POST/boot still open under #119. Evidence: guest-runs/next82-boot-network-20261006
and guest-runs/next82-diagnostics-network-20261006 under nextstep-bringup.

The external NeXTSrc archive and original SDK remain read-only. Keep their
historical makefiles; add an external CMake overlay under
`llvm/utils/nextstep/original`, generating Ninja targets under `/mnt/build/llvm`.
Do not run the historical makefiles or add sources with unreviewed directory globs.

The coordinator owns original-source acceptance and the shared compiler.
Current parallel work covers original WindowServer (#98), standalone C adapters,
and standalone assembly adapters (#82). The coordinator owns shared CMake wiring,
compiler integration, and guest acceptance.

## First implementation and acceptance

- Configure a cross toolchain with the canonical Clang, LLVM archive tools,
  `m68k-next-nextstep`, original SDK, and compile-only CMake compiler checks.
- Preserve the established M68040, GNU89, soft-float and historical common-symbol
  policy. Use original target definitions where the historical makefiles require
  them; do not remove unsupported source units to claim success. Record strict
  results first. An explicit legacy-diagnostic option may demote the archived
  GNU89 return/pointer constructs to visible warnings; guest execution remains
  required and incompatible ABI types must still be investigated.
- Add executable targets for echo, wc, diff/diffh, tbl, dc, and compress. Run
  independent output/status checks in the existing pinned NeXTSTEP guest.
- Attempt complete libdb and libm source lists and the original Objective-C runtime.
  Separate archive or object compilation from linking and execution acceptance.
  The objc-34 recipe is exactly 15 Objective-C files, `except.c`, and mandatory
  `objc-msg.s`. Its historical `Makefile.lib` `.s.o` rule runs
  `$(AS) -o $@ $*.s`; `Makefile.common` invokes `$(CC) -MD -E` on assembly only
  for dependency generation. Do not add a preprocessing step to the runtime
  assembly build. Translate only its explicitly recognized NeXT Motorola
  syntax in an output-only adapter, and keep archive acceptance distinct from
  guest runtime acceptance.
  The maintained O0 `nextstep-original-objc-fixture` statically links the
  resulting archive with the original SDK import archive and compiler-rt. Its
  link map attributes `_objc_msgSend` and `_objc_msgSendSuper` to
  `objc-msg.s.obj`, and the selected `Object` methods to `Object.m.o`; object
  checks cover fragile-runtime metadata and the two-integer M68k stack ABI.
  Both the original six-check fixture and separate +load-before-main fixture
  now pass in the pinned NeXTSTEP 3.1 guest with status 0 (#93 closed). This
  remains bounded runtime acceptance, not complete Objective-C/AppKit coverage.
- Build the libc ANSI source group as an independent component before expanding
  other historical libc subdirectories. The original `libc-34.1/libc/ansi`
  archive keeps its exact 42 Makefile C units; a fingerprinted output-only
  adapter handles two obsolete private-header includes without changing the
  archived source, SDK, or Makefiles. The pinned guest fixture links the SDK
  `libsys_s.a` import archive and canonical compiler-rt, verifies five original
  public functions through the link map, and passes 32 checks at both O0 and O1
  with status 0. This accepts the bounded ANSI component only; continue treating
  the rest of libc as separate component targets and record their own blockers.
- Build the original `libc-34.1/libc/stdio` archive from all 38 `CFILES` in its
  Makefile. Strict diagnostics first exposed a `void`/`volatile void` declaration
  conflict for `exit` and unsupported cast-lvalue pointer updates in `fread` and
  `fwrite`; fingerprinted output-only adapters align the exit declaration and
  express those byte advances as ordinary pointer assignments. Strict mode also
  rejects `findiop.c`'s implicit-int `f_prealloc` empty return; the selected
  legacy-diagnostics build leaves its return warning visible. The Clang warning
  for the header's qualified-void `exit` return remains visible as well.
  Link a fixture with the SDK import archive and toolchain-queried compiler-rt,
  verify seven original function definitions and ten original archive members,
  and tie each symbol's link-map index to its unique defining archive member.
  In particular, `fclose` must resolve to original `flsbuf.c.obj`; an SDK-only
  definition is insufficient. The O0 guest run passes all nine checks with
  status 0 and writes 1,025 bytes; its no-argument control fails with status 2.
  The previous O1 stall was resolved after #92; a fresh O1 fixture passes all
  nine checks with status 0. Both optimization levels pass compile/link and
  bounded guest execution checks. The fixture round-trips
  `BUFSIZ + 1` binary bytes through the original buffered stream functions.
  This accepts only the bounded stdio component; other libc components keep
  their own build and guest acceptance gates.
- Build `libc-34.1/libc/gen` from all 71 CFILES in its archived Makefile.
  `prepare-libc-gen.rb` fingerprints the exact Makefile/CMake recipe, every
  source unit, selected public and SDK headers, and every staged output. It
  stages all translation units, applies only guarded source/header repairs,
  and maps 21 obsolete private include names to byte-identical SDK headers.
  The repairs align the `abort` declaration, internal helper and public
  function types, the `getpwent` token-paste macro, `qsort`'s definition with
  its archived header, `initstate`'s old-state return, syslog string
  qualifiers, and the `cthreads` entry-point type; one old M68k inline
  assembly spelling is translated to equivalent GNU syntax. Strict O0 and O1
  builds compile all 71 units, and the post-build archive gate verifies every
  member against the Makefile list. Historical warnings remain visible and
  no legacy-diagnostic demotions are enabled. The maintained smoke target links
  against this archive and proves five selected definitions in its link map.
  O0 and O1 guest fixtures passed all 16 checks, including undersized random-state
  rejection without changing the active buffer. Full libc acceptance remains open.
- Record source, SDK, toolchain, executable and build-layer hashes. Verify archived
  source and SDK hashes remain unchanged. Add maintained format gates for
  executables. Keep existing Ruby/Ninja helpers operational.
- File deduplicated issues for concrete compiler/linker failures. Commit and push
  every completed change. Integrate by rebase only after review and appropriate
  validation; update the shared compiler only for tested compiler changes.

This milestone does not promise a complete replacement libc, shared-library
creation, native FPU, AppKit, or kernel boot. Larger attempts should identify the
next concrete compiler/platform work rather than wait for every small utility.

## Full-OS direction and current implementation slice

The eventual goal is a complete source-built OS (#97). Inventory release
compatibility and missing components before claiming complete source coverage.
WindowServer/Display PostScript is a separate workstream (#98), with AppKit,
Mach/kernel/drivers, desktop/session, and image assembly following their own
component acceptance. Original SDK/runtime interoperability remains supported.

The next approved slice uses external CMake/Ninja projects and original read-only
sources. WindowServer first preserves make-config/package manifests and attempts
all selected source groups at O0; native generators and target PS.VM generation
are separate targets. Its archived profile is MC68020/Mach/68881 and must not be
silently replaced by a soft-float profile. Standalone fixes address C declarations
and legacy assembly through guarded output-only adapters, then attempt genuine
boot/diagnostics links at the original addresses. No boot/GUI acceptance is
inferred from object or archive generation. Root reviews and pushes each tested
checkpoint and integrates by rebase. Detailed source-derived failures belong to
#82/#98; new compiler defects get deduplicated issues.

## DMA CSR guest checkpoint (2026-10-11)

The original v66 ROM and mk108.1 DMA header confirm 32-bit CSR accesses. The
output-only POT.h adapter makes the two CSR pointees volatile; adjacent O1
32-bit loads and masks replace the unsafe narrowed byte accesses. Original
source files and the emulator remain unchanged. The source ROM completes the
SCC/SCSI/Enet/ECC portion, accepts interactive monitor help, then fails the RTC
tick test with 0x91. Explicit `b sd(0,0,0)` reaches the separate SCSI message 2
reset loop. These are tracked in #125 and #126; full boot is not accepted.

Root validation used compiler d66dc5b8e499 and overlay 3ae299b044a7: 97 helper
tests with 520 assertions, independent bitwise CRC and all S-record payload
roundtrips. PROM SHA256 is
`87aff46d25d9b1654bf7a8f9d1e83222f980f0143e3154392626edca386c4a76`;
allocation is 128,464 of 131,072 bytes. Receipts and fresh screenshots are in
`/mnt/build/llvm/next82-batch-20261011/rom-acceptance.json` and
`/mnt/build/llvm/nextstep-bringup/guest-runs/next119-volatile-csr-20261011`.
