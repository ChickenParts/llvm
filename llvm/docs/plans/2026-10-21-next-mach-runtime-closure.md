# Original Mach runtime closure: compile, startup, and linker boundaries

Related: #140, #98, #215. Original libc sources remain unchanged. The selected
NeXTSTEP 3.1 SDK does not supply the older exact `port_enable`, `port_disable`
and `PORT_ENABLED` exports expected by the original WindowServer.

## Compile and raw static-link probe

The maintained toolchain compiles original
`libc-34.1/libc/mach/{compat.c,mach_data.c,mach_init.c}` as M68k GNU90 objects
without source changes. `compat_init` allocates the port set; original
`mach_init` calls it after task/bootstrap initialization; `mach_data` owns
the globals and points `mach_init_routine` at that initializer.

A small CMake/Ninja probe links those three objects, a minimal main checking
`PORT_ENABLED`, selected SDK crt0 and libsys_s, and compiler-rt. It does not
inject an initializer, add symbol aliases, suppress undefined symbols, or run
in a guest. The raw-object link succeeds, but is not runtime acceptance:

| Symbol | Link address/owner |
| --- | --- |
| `_mach_init_routine` | local original data, `0x4018` |
| `_PORT_ENABLED` | local original data, `0x4034` |
| `__mach_init_routine` | SDK fixed-VM import, `0x040102b0` |
| `__xxx_PORT_ENABLED` | SDK fixed-VM data, `0x040102a4` |

Disassembly of `start` shows it reads `0x040102b0` and calls that function
pointer. It bypasses the local original initializer. Therefore the missing
symbols appearing in an executable is insufficient: the original local
`PORT_ENABLED` is not established as initialized by startup.

The original static-libc recipe includes `IND_LIST` indirection, including
`_mach_init_routine`. The next static-route experiment must reproduce that
original archive/startup recipe and verify one coherent data/initializer
owner. A manually invented alias or a call inserted into the consumer would
not qualify. The current active original-source CMake project has no complete
Mach archive target; archived full-libc recipe files alone do not establish
that the recipe is configured or executable.

Probe project, binary and map:
`/mnt/build/llvm/next140-closure-20261021/probe-{src,build}`.
These artifacts are exploratory, not a supported runtime package.

## Fixed-VM shared-library emission is separately missing

The original shared-runtime route produces a matched `libsys_s.B.shlib` and
`libsys_s.a` import archive. Original mkshlib calls the link editor with
`-fvmlib`. Current LLD can consume historical FVMLIB imports, but does not
select `MH_FVMLIB` as an output type.

Independent minimal reproduction with shared compiler/linker `89418f755512`:

```asm
.text
.globl _start
_start:
  rts
```

```sh
clang --target=m68k-next-nextstep -mcpu=M68040 -c probe.s -o probe.o
ld64.lld -arch m68k -static -fvmlib -e _start -o probe probe.o
llvm-objdump --macho --private-header probe
```

The link warns that `-fvmlib` is obsolete and succeeds with file type
`EXECUTE`. It does not create a fixed-VM shared library. This precise emitter
gap is #215; its local reproduction is under the probe directory above.
Adding emission and qualifying a complete original shared-runtime/import
pair are distinct gates. This finding does not prove a faithful original
static-runtime closure is impossible; that smaller route remains under
investigation before choosing the larger shared-runtime rebuild.

## Original archive recipe: guest qualification

The unchanged original `cc-31.1/misc/{indr,ar,ranlib}.c` now compile as
M68040 executables. The build uses coherent original cc/libc/mk headers,
`EXPORT_BOOLEAN`, GNU89, and the existing approved implicit-function
redeclaration mode for ranlib. It omits the original generated `vers.o`
identification string; this is a documented probe limit, not a complete
reproduction of the misc Makefile. No consumer source/header was edited.

In a disposable child using frozen experimental QEMU
`1f0731494eab842e1ce47afe4bf599a70b2847a1c695cdc3d7331056f97c5efa`
and the pinned source kernel, original indr's no-argument and missing-file
paths returned 1 with correct diagnostics. Its three individual translations
returned 0. Original ar, ranlib, and full-IND_LIST archive generation each
returned 0. The guest was restarted from its pinned launch receipt after its
previous process/socket were absent; the successful first-run screenshot was
preserved and the archive procedure was freshly executed.

The three-object archive was incomplete: the original `IND_LIST` redirects
`_bcopy` to `__bcopy`, while the SDK supplies `_bcopy`. Adding the unchanged
original `next/gen/bcopy.s`, assembled natively with the existing
`-m68k-register-prefix-optional` mode, supplies the original recipe dependency.
No made-up alias or duplicate-symbol suppression was used. The original tools
then regenerated the four-object archive successfully in the guest.

That archive links the small startup probe with no undefineds. Its output has
`_PORT_ENABLED == __PORT_ENABLED == 0x4034`, local
`__mach_init_routine == 0x4018`, and local `__mach_init == 0x262e`.
CRT0's `tst.l` and pointer load now read `0x4018`, not SDK `0x040102b0`.
Correction to the initial report: the screenshot was misread. The guest
printed `Floating exception` and `ORIGINAL-MACH-STARTUP-STATUS=136`, not zero.
The expanded port-state fixture likewise exits 136. Thus the link map proves
initializer ownership, but neither original port-set initialization nor
runtime compatibility has passed. The initial success claim in commit
fcf15d54cf8c and the corresponding #140 comment is withdrawn. Preserve the
screenshots as failure evidence; do not treat symbol resolution as runtime
acceptance. No complete WindowServer or event-port acceptance is claimed.

The expanded port-state fixture initially exposed linker issue #216:
N_INDR names remain undefined until LLD's final alias pass, causing duplicate
alias members to be extracted from the later SDK archive. Original ld enters
aliases during input processing and avoids the second extraction. Actually
loaded strong duplicate aliases must still fail; coalescing them would mask
the bug. The maintained optional Ninja fixture and reduced archive regression
keep this next gate reproducible.

Evidence: `/mnt/build/llvm/next140-indr-acceptance-20261021/`, including
`STAGED-INPUTS.json`, `EXTRACTED.json`, original/generated archive bytes,
link argv/maps/disassembly, baseline failure logs, and source-backed
`alias-contract.md`. Guest screenshots and pinned launch receipt are under
`nextstep-bringup/guest-runs/original-indr-20261021/`. Extraction scratch was
removed after retaining results; the disposable QCOW2 remains preserved.

## 2026-10-24 original libc stdio source groups

The read-only probe under
`/mnt/build/llvm/next217-next-20261024/stdio-probe/` derives 38 original
`libc/stdio` CFILES from its Makefile plus the one original
`libc/next/stdio/doprnt.c` CFILE. With the already-qualified
`-fnext-pointer-target-qualifier-compat` mode, 37 of the 39 files compiled;
only `fread.c` and `fwrite.c` required the existing
`-fgnu-lvalue-casts` mode. The qualified probe passed all 39 without changing
source bytes.

The new default-off `NEXT_ENABLE_ORIGINAL_LIBC_STDIO` option builds the two
groups independently under `next_original_policy`. The maintained Ninja run in
`/mnt/build/llvm/next217-next-20261024/maintained-stdio/` ran the qualified MIG
identity check first, then the stdio source membership/hash check, then all 39
compiler commands and both archive commands. The stdio checker fixture also
passes its valid-source, changed-Makefile-membership and changed-source-hash
cases. Command inspection confirms `-fgnu-lvalue-casts` appears only for
`fread.c` and `fwrite.c`. All 39 CMake object files byte-match the qualified
direct-source probe objects.

`libnext-original-libc-stdio-group.a` contains exactly the 38 Makefile CFILES
in their original order and has SHA-256
`36fe64bccd280efdd4766827efdca1002e46e34f63fe36c012dbcc61ea31adcf`.
`libnext-original-libc-next-stdio-machine.a` contains only `doprnt.c` and has
SHA-256 `20dcb66b34e4d54808840c2c6f94f95a0cfd0ea573615064dbb29a171c2c1fb8`.
The checked-in source manifest pins all 39 original C inputs and the checker
compares each group against its original Makefile. Original SDK trailing-token
warnings, old non-prototype calls/definitions, `doprnt.c` assignment-in-condition
warnings and the `exit.c` noreturn warning remain visible.

This is original object/archive group acceptance only. Neither archive was
linked into a runtime or guest fixture; the result does not establish stdio
semantics, full libc closure, or a complete static runtime.

## 2026-10-24 original libc syscall-provider subset

The read-only prerequisite probe at
`/mnt/build/llvm/next217-next-20261024/syscall-probe/` compiled the unchanged
original `libc/next/sys/{_exit.s,getrlimit.s,write.s,cerror.s,gettimeofday.c}`
with native CPP, MC, and Clang. All five outputs match the probe objects
byte-for-byte in the maintained Ninja target under
`/mnt/build/llvm/next217-closure-20261024/syscall-providers/`. The maintained
build ran qualified MIG identity validation, then source membership/hash
validation, before preprocessing or compiling these members. The checked-in
manifest also pins the original `next/sys/Makefile` hash.

`libnext-original-libc-syscall-providers.a` contains exactly the five selected
members and exports `__exit`, `_getrlimit`, `_write`, `cerror`, and
`_gettimeofday`. In this archive's isolated inventory, unresolved providers are
`_cthread_set_errno_self`, `_errno`, `_localtime`, and `_syscall` (plus the
assembly calls to `cerror`). The original source groups contain the corresponding
thread errno, `errno.c`, `ctime.c`, and `syscall.s` providers. This archive is a
bounded object prerequisite, not the historical complete `syslib` or runtime;
no syscall semantic or guest execution claim is made.

The archive SHA-256 is
`b67ff3050045987d4a879fe1e1c98eb46f895af0c768bd6ef51b42ded66dfdce`.
Original SDK/MK trailing-token warnings remain visible. The original sources
and headers were not rewritten or staged.

A separate raw-CSU reachability check under
`/mnt/build/llvm/next217-closure-20261024/` now combines these five providers,
30 additional unchanged providers, the original available archives, and the
shared compiler-rt `___nedf2` provider. Its raw relocatable CSU object has no
undefined symbols, and the startup-diagnostic static executable links. This
does not use the original `IND_LIST`/`indr` archive recipe and is not guest or
runtime acceptance; those gates remain separate.

## 2026-10-24 original startup-closure provider subset

The source-preserving default-off target builds exactly 30 unchanged C and
assembly members from the original `ansi`, `gen`, `next/ansi`, `next/gen`, and
`next/sys` Makefiles. Its manifest pins all 30 source hashes, five Makefile
hashes, and 20 headers found in the measured dependency scan. The maintained
Ninja run checked qualified MIG identity first, then source, recipe, and header
identity before any standalone compile. The archive checker verifies exactly
these 30 members and the 116 measured global definitions. This set includes
`next/sys/syscall.s` and defines `_syscall`; `_localtime` is outside the exact
30 sources and is not currently pulled into the startup closure.

All 30 maintained objects are byte-identical to the direct native probe under
`/mnt/build/llvm/next217-closure-20261024/`. The archive
`libnext-original-libc-startup-providers.a` has SHA-256
`62eb67ee4b9f147c5c3c0bbbe5f944ecae3f1b35dcede5eb3f46778afdd90479`.
Historical SDK/MK header and old source warnings remain visible (234 warnings,
no compile errors).

Separately, raw-CSU startup reachability linked the startup main, the available
original archives, the five syscall providers, these 30 provider objects, and
shared compiler-rt `___nedf2`. The raw relocatable CSU object has no undefined
symbols, and the startup-diagnostic static executable links. This path does not
use a borrowed `IND_LIST` or the original `indr` archive recipe; guest and
runtime acceptance remained open at this stage, before the measured O1
machine-thread profile below. The then-current minimal raw guest startup
attempt faulted with bus error 138 before its `main` marker. The missing
`ur_cthread_self` return value had not been established as the cause. The
receipt-backed O1 closure result below qualifies a bounded later run, not the
historical `IND_LIST`/`indr` archive or full #217 runtime.

## Arithmetic failure isolated in the retained shared runtime

Read-only hardware breakpoints caught the expanded fixture at original kernel
`zerodiv` (`0x040017ea`). The 68040 exception frame records instruction address
`0x05013d46` and next PC `0x05013d4e`. The actual shared library was extracted
from the stopped guest, rather than assuming it matched an SDK file. Its
symbol table and disassembly identify:

```text
_NXCreateZone:
05013d40  add.l   0x040102a0, d0
05013d46  divul.l 0x040102a0, d0:d0
05013d4e  muls.l  0x040102a0, d0
040102a0  _vm_page_size  (retained shared-library data)
```

This is an integer divide-by-zero using the retained runtime's page-size
global, not evidence of a generated FPU instruction failure. The four-object
original archive has a separate `__vm_page_size` at `0x4030`; successfully
redirecting CRT0's initializer does not establish coherent ownership of all
the shared runtime's cached state. The exact earlier initialization path
remains to be traced. Do not repair this by injecting page-size assignments,
calling a second initializer from the consumer, or rewriting original code.
A matching original runtime closure is still required.

Both guest executables were independently extracted and verified byte-for-byte
against their host link outputs. The expanded fixture SHA-256 is
`8c3f77a7fc6e5b39250bba97c51be5d34de1ed1a9294c432887bbfadedcb4169`.
The original generated archive and all inputs remain preserved. The stopped
guest has no remaining hardware breakpoints; no guest code or data was changed
by the capture. `arithmetic-capture.json`, extracted `guest-libsys_s.B.shlib`,
and `EXTRACTED.json` retain the evidence. User-virtual code bytes read through
the debugger at the kernel stop are not used for instruction attribution;
that attribution comes from the independently extracted loaded library.

## Alias archive selection qualified separately

The #216 linker fix claims NeXT N_INDR names during input processing and
retains eligible local archive providers until fixed-VM ownership is known.
Provider selection finishes before alias values are copied. Actual duplicate
loaded aliases remain errors; local definitions still override physical
fixed-VM imports. References that trigger loading an alias retain their state
through both archive and `--start-lib` paths.

All 19 selected NeXTSTEP/alias regression files pass, including the reduced
original duplicate, late import/reference orderings, the former zero-address
relocation, forced duplicates, and queued-provider cases. The maintained
original Mach fixture now links with the original generated archive and no
undefineds. Its bytes remain exactly the captured failing guest executable
(`8c3f77a7fc6e5b39250bba97c51be5d34de1ed1a9294c432887bbfadedcb4169`).
Thus #216 removes the link blocker; the integer divide-by-zero and full
runtime closure remain open under #140. Test and link logs are
`final-qualified-lit.log` and `final-qualified-link.log` in the evidence
directory above. Independent review reproduced the late-reference defect
before its correction and confirmed reference preservation afterward.

## 2026-10-23 retained-runtime audit and native CSU prerequisite

The bounded first-stage audit does not yield a faithful unchanged-source recipe
for the selected retained 3.1 runtime. Original `compat.c` needs `PORT_ENABLED`
and must have `compat_init()` called to allocate that port set. The original
owner is `mach_data.c`; its initializer hook points to original `mach_init`,
which calls `compat_init`. The actual extracted retained library instead has
`_xxx_PORT_ENABLED` and no `_compat_init`/legacy port wrapper exports. Its
`_mach_init_doit` (0x0502e4a2..0x0502e528) initializes retained `_vm_page_size`
at 0x040102a0 and returns without initializing the original compatibility set.
Neither keeping that hook nor replacing it with the four-object archive gives
one coherent initialized state. Do not add a private port variable, alias the
obsolete slot, insert a compatibility initializer or patch the consumer.
This is a conclusion about this selected source/runtime combination, not proof
that no historical matching binary library exists elsewhere.

Proceed with coherent original static runtime/startup #217. The later matched
original shared-runtime/import pair is #218, requiring emitter #215. These are
staged routes, not simultaneous prerequisites for the immediate #140 consumer.

Fresh native compilation of unchanged `next/csu/crt0.s` exposed #229: the
existing bounded #161 parser accepted N_SO/N_FUN but rejected the two N_LSYM
type strings and three N_GSYM global declarations. Native support now retains
these record types and their supplied values through object, relocatable and
final links. Constant-valued declarations stay NO_SECT/value zero: their
embedded global names are not converted into addresses. Unsupported kinds and
malformed values remain errors; `-S` still strips the records.

The maintained original project now offers:

```sh
ninja -C ORIGINAL_BUILD nextstep-original-libc-csu-objects
ninja -C ORIGINAL_BUILD nextstep-original-libc-csu-relocatable
```

The targets apply the original CPP definitions to the original `crt0.s`,
assemble it natively with optional register prefixes, compile original
`init_shlibs.c` and combine the objects with `ld -r`. No translator or inserted
initialization is used. LLD supplies the FVMLIB boundary symbols natively.
The result is a **raw, pre-indr CSU object**, not installed startup, a full
static libc, or a runtime acceptance result. Existing archived full-libc
modules remain inactive; activating them blindly would restore obsolete
adapter dependencies. Original archive ordering, genuine `indr -n` startup
processing and complete runtime dependencies remain #217 work.

Evidence: `/mnt/build/llvm/next217-native-startup-20261023/`. Both new focused
regressions failed against the old assembler as expected. Nine selected
MC/LLD STABS regressions pass with the candidate feature tools. Direct original
CSU preprocessing reports the six historical `#endif` trailing-token warnings;
assembly and relocatable combination succeed without removing debug records.
Independent read-only review found no correctness issue for the constant-valued
records and requested the real-original-input build, which now passes through
the maintained targets. This checkpoint performs no guest run and does not
claim the page-size runtime failure is fixed.

## Original libc Mach interface generation and sixteen-unit C archive

The existing source-built original `sgcmds-18` MIG executable remains reusable:
its actual bytes match `c4bd1afc0cc0b1606a903e6ac00d221d7b7ebb42cba394d29894901f1f8f2cbc`,
and all thirty pinned original generator source inputs match. It was compiled
at `6ff49993d610`, explicitly distinct from the current shared compiler.

All five actual original libc interface definitions (mach, exc, mach_host,
servers/bootstrap, servers/netname) were preprocessed with shared `cf98d7e2fdc6`
and the matching original mk headers. In the owned disposable source-kernel
guest, original MIG returned zero for each interface. Original Makefile header
forwarding for exc/mach_host was performed as generation, without editing
archived inputs. The guest archive was independently extracted; its generator
and all five preprocessed input files match host hashes/bytes. The maintained
`nextstep-original-libc-mach-mig-inputs` Ninja target now reproduces all five
inputs byte for byte. The guest is paused; no consumer runtime was executed.

The optional maintained `nextstep-original-libc-mach` target compiles all
six generated and ten original C units into `libnext-original-libc-mach.a`.
The initial direct build exposed the original boolean-export guard and
`exception.c`'s header/definition pointer qualifier mismatch. Selecting the
original `EXPORT_BOOLEAN` header API and the already-qualified, narrowly scoped
`-fnext-pointer-target-qualifier-compat` mode clears these errors without source
edits. All sixteen objects and exact archive membership pass. Seven receipt
identity tests (nineteen assertions) verify qualified input acceptance and
rejection of changed generated bytes, failed generation, changed recipes,
kernel definitions/release profiles, and input symlink escapes.

The external receipt/handoff is explicitly trusted provenance, not authenticated
by a hash checker. Current generated files, original interface/recipe inputs,
all supplied generator source pins, kernel definitions and release headers are
checked before build. The checked-in README documents required inputs and
scope. This stage does not restore archived source adapters, activate the old
full-libc modules, include the separate Mach trap assembly, perform final
archive ordering/`indr` installation, or establish coherent runtime semantics.
The compiler correctly warns about an original stack-buffer return in
`mach_NeXT_exception_string`; it was not silently patched or runtime-qualified.

Evidence under `/mnt/build/llvm/next217-native-startup-20261023/` includes
`MIG-REUSE-AUDIT.json`, `MIG-GENERATION.json`, the extracted original outputs,
`maintained-mach-final.log`, `mach-identity-tests.log`, and actual guest status
screenshot `mig-generation-20261023.png` in the owned original-indr guest.
Owned temporary raw extraction scratch was removed after retaining the archive
and hashes. The full static-runtime and original startup failure remain #217
and #140 acceptance gates.

## 2026-10-23 original libc/threads object prerequisite

The maintained CMake project has an explicit opt-in thread build gated by the
matching original kernel headers, generated MIG receipt/output directory, and
release headers:

```sh
cmake -S ORIGINAL_SOURCE/llvm/utils/nextstep/original -B ORIGINAL_BUILD -G Ninja \
  -DNEXT_ENABLE_ORIGINAL_LIBC_THREADS=ON \
  -DNEXT_LIBC_MACH_KERNEL_ROOT=ORIGINAL_MK \
  -DNEXT_LIBC_MACH_RELEASE_DIR=ORIGINAL_RELEASE \
  -DNEXT_LIBC_MACH_MIG_DIR=QUALIFIED_MIG_OUTPUTS \
  -DNEXT_LIBC_MACH_MIG_RECEIPT=QUALIFIED_MIG_RECEIPT
ninja -C ORIGINAL_BUILD nextstep-original-libc-threads-c-objects
ninja -C ORIGINAL_BUILD nextstep-original-libc-threads
```

The C object target compiles the unchanged twelve `CFILES` in the original
`libc/threads/Makefile` with MTHREAD and `EXPORT_BOOLEAN`, GNU89, M68040,
soft-float, and the existing narrowly scoped pointer-qualifier compatibility
mode. `spin.c` and `thread.c` come directly from `threads/next/`. Their twelve
Mach-O objects match byte-for-byte the independent qualified direct-compile
audit under `/mnt/build/llvm/next217-native-startup-20261023/thread-audit/`.
The original `next/null_csw.s` preprocesses and assembles to the expected
symbol-empty `csw.o`; the C sources `ipc.c`, `spin.c`, and `unix.c` also produce
symbol-empty objects in this profile.

The archive target also preprocesses and assembles the actual `next/lock.s`
with native MC, retaining the original lock definitions without rewriting its
assembly. The current shared `llvm-mc` rejects `tstb a0@` at original lines 15
and 43 with `invalid operand for instruction`. Consequently the full thread
archive is not produced: this is an explicit MC support gate, not a successful
archive or a reason to replace the lock implementation. The original Makefile's
`cthread_inline` AWK call optimization is not part of this direct-object target;
its historical call-rewrite behavior remains an outstanding recipe-parity
gate. No assembly or consumer source is adapted.

The recorded MC failure is in
`/mnt/build/llvm/issue217-libc-threads-archive-20261023/thread-s-build.log`
for the shared `llvm-mc` binary with SHA-256
`1aa11d7bf2ba997a08d9ddca1842f0698ff9d50dc6b4c9bb143d2497da18c85c`. The
twelve C object digests match the qualified direct-compile audit, whose full
command and diagnostics are retained in `thread-audit/qualified-build.log`.

The direct MTHREAD objects leave no undefined `_cthread_sp`; the original
`stack.c` defines that function. This removes the suspected missing-external
blocker for this object set, but does not qualify stack semantics. The original
`next/thread.c` `ur_cthread_self` still falls off its non-void function after
`trap #5`; the visible `-Wreturn-type` warning and generated undefined local
slot are retained, with no source patch. Do not use these objects for runtime
acceptance. The companion symbol inventory at
`/mnt/build/llvm/next217-native-startup-20261023/CURRENT-UNDEFINED.json` is
explicitly not a final link, archive-ordering result, or runtime qualification;
it still lists external libc, allocator/fork, stdio, setjmp, memory, syscall,
lock, and fixture-main dependencies.

Separately, original `indr -n IND_LIST` now passed in the owned guest against
the native raw CSU object. It created and extracted `crt0.o`; all three guest
inputs match their host bytes. It redirected `_NXArgc` to `__NXArgc`, `_environ`
to `__environ`, and `_mach_init_routine` to `__mach_init_routine`, preserving
the STABS records. Receipt, symbol listing, and screenshot:
`/mnt/build/llvm/next217-native-startup-20261023/CSU-INDR.json`,
`csu-indr-symbols.txt`, and `csu-indr-20261023.png`. This is a bounded genuine
`indr` result, not installed CSU, an automated maintained handoff, a complete
static runtime, or runtime execution. Original CSU install variants/profiling
and automated `indr` handoff remain open.

The separate STD Mach-trap SFILES prerequisite now also builds natively via
`nextstep-original-libc-mach-traps`. It preprocesses original `mach_traps.s`
and original `kern/syscall_sw.h`/`machine/syscall_sw.h` with the previously
qualified escaped-hash CPP mode, then assembles with native MC. The resulting
single-member archive retains the expected task/thread/message trap entry
symbols; disassembly shows original trap #3 sequences and supplied immediate
numbers. Four historical CPP trailing-token warnings remain visible. No source
or assembly was rewritten. This accepts the original STD trap object/archive
prerequisite only; PROF behavior and actual kernel/runtime calls remain to test.

## Native memory and jump assembly prerequisites

A fresh isolated Ninja audit of the original memory/jump inputs initially
selected the non-GNU `cframe.h` branch and rejected split `_ name` labels.
Original `cc-31.1/cc/gcc.c` lines 243/261 explicitly supply `__GNU__` for assembly.
Selecting that existing source profile, alongside the already-qualified escaped
hash mode, allows all five original inputs to assemble natively without edits.
The maintained optional `NEXT_LIBC_BUILD_MEMORY_CORE=ON` /
`nextstep-original-libc-memory-core` target now builds exact members `bcopy.o`,
`bzero.o`, `strncpy.o`, `_setjmp.o`, `memmove.o`. These are bounded STD prerequisites,
not the final historically ordered libc, profiling qualification or guest tests.
`_setjmp.o` supplies the non-signal jump pair; do not describe it as acceptance
of signal-saving `setjmp.s`. Evidence lives in `memory-audit/` and
`memory-maintained-{configure,build}.log` under the current #217 artifact root.

### Native thread archive checkpoint after the TST fix

The recorded lock.s failure was a native MC gap: TableGen lacked the byte TST
address-indirect form while providing its operand class and long counterpart.
Adding `TST8j` clears both original `tstb a0@` sites without source changes.
The feature compiler/MC build succeeds; all 113 M68k arithmetic MC regressions
pass, including exact Sun syntax encoding `[0x4a,0x10]` and rejection of a bare
address register. Actual original lock.o disassembly confirms both byte tests,
real spin/mutex entry points, TAS and CAS sequences.

The maintained full `nextstep-original-libc-threads` target now passes with
native feature MC, producing exactly fourteen members and passing the archive
symbol checker. The MIG identity checker runs first. A coordinator reconfigure
initially used the wrong source-directory path for the existing CMake cache;
rerunning with the existing source location and explicit feature MC clears
that host configuration error. No build cache or original input was deleted.

This is object/archive qualification only. The original missing-return trap
contract, omitted historical inline optimizer and full coherent runtime remain
open as described above. Evidence under the current #217 artifact root:
`m68k-tst-feature-build.log`, `m68k-tst-arithmetic-lit.log`,
`threads-feature-archive.log`, and `original-thread-lock-disassembly.txt`.

## 2026-10-24 source-preserving allocator subset

The read-only symbol audit at
`/mnt/build/llvm/next217-next-20261024/next-step-audit.md` identified the
three unchanged `libc/gen` sources `malloc.c`, `cfree.c`, and
`malloc_server.c` as a bounded allocator subset. The maintained
`NEXT_ENABLE_ORIGINAL_LIBC_ALLOCATOR_SUBSET` option is default-off. When enabled,
`nextstep-original-libc-allocator-subset` builds exactly those three original
sources under `next_original_policy` and the already qualified
`-fnext-pointer-target-qualifier-compat` mode. The qualified MIG identity
target is a prerequisite to the C compile commands; the module guards the
output directory against the original kernel, MIG, receipt, and release inputs.

The fresh Ninja build under
`/mnt/build/llvm/next217-next-20261024/maintained-allocator/` passed the MIG
identity command first, compiled the three original C files, archived exactly
`malloc.c.obj`, `cfree.c.obj`, and `malloc_server.c.obj`, then passed the Ruby
membership/symbol checker. Direct `llvm-nm` inspection confirmed `_malloc`,
`_free`, the three `__malloc_fork_*` hooks, `_cfree`, and
`_mallocProtocol_server`. Source and object hashes match the coordinator's
direct-source probe. The objects still leave ten unique names unresolved after
accounting for `_free` within the archive and the eight providers present in
the accepted Mach/memory/thread input set; `malloc_server.o` retains all four
callback references. The exact archive hash, symbols, and paths are recorded
in `symbol-inventory.json` in the artifact directory.

This is a source-subset object/archive result, not the seventy-member historical
STD `genlib`, a closed link, or allocator/fork runtime qualification. The
independent attempt to compile original `port_listen.c` still fails at line 67
on its `void (*)()` versus `cthread_fn_t` function-pointer mismatch; that
diagnostic remains visible and unmodified. The original `malloc.c` missing
return warning and historical header warnings also remain visible.

## Bounded machine-thread O1 profile

The default-off `NEXT_LIBC_THREADS_MACHINE_STD_OPTIMIZATION=ON` option adds a
measured profile for only original `libc/threads/next/thread.c`. It requires
`NEXT_ENABLE_ORIGINAL_LIBC_THREADS=ON`; the other thirteen thread archive
members keep the configured optimization level. The profile maps the original
threads Makefile `STD_COPTS=-O -g` optimization selection to Clang `-O1`. It
does not claim historical debug information or the `cthread_inline` AWK pass.
The original source remains unchanged, including the visible missing-return
warning in `ur_cthread_self`; this is a compiler-profile workaround, not a C
semantic fix.

The new `check-libc-threads-machine-abi.rb` pins the original Makefile,
`next/thread.c`, and the two relevant headers. Its code-level object check
requires `_cthread_set_self` to pass the first stack argument in D0 to trap #6
and `_ur_cthread_self` to retain D0 from trap #5 through RTS. The default-off
profile does not run this O1-specific guard. A negative check against the O0
object rejected its trap #5 return code, confirming the guard distinguishes the
measured compiler profile.

Fresh Ninja builds with the profile disabled and enabled produced archives with
the same fourteen-member order. Thirteen members were byte-identical; only
`thread.o` differed. Its O0 SHA-256 was
`7de1044b30ecdfeecd61fb5e1439742300ae3a9ed26828d4e44c9aa2983421f5`, and its
O1 SHA-256 was
`6ef1f5f6259e57cab0ab387a6031f8b15cbe7b1db13e78878d37b79e410b6603`. The O1
archive build passed the archive membership/symbol checker and the machine ABI
guard; the Ruby guard test also passed. Build logs are in
`/mnt/build/llvm/next217-closure-20261024/thread-o1-maintained-{off,on}/`.

The persisted fixture `libc-threads-allocation-port-smoke.c` checks nonnull
thread self, `cthread_set_self` roundtrip, malloc/fill/verify/free, and port
allocate/deallocate. A direct O1 `thread.o` replacement passed this fixture in
a fresh pinned guest: it wrote `NEXT-STATIC-ALLOC-PORT-OK` and exited 0. This
was followed by a receipt-backed run using the maintained fourteen-member
original thread archive, its opt-in O1 `thread.o`, measured component archives,
and the raw CSU/static diagnostic closure. The test set passed startup,
allocation/port, and full port-state fixtures, each with status 0. The full
port-state fixture checks nonzero `vm_page_size`, nonzero startup
`PORT_ENABLED`, initial empty membership, null-port enable/disable, allocated
port membership, removal, repeated disable, and cleanup. The repository fixture
`libc-mach-compat-smoke.c` now retains the `vm_page_size` check as exit code 12.

The machine-readable receipt is
`/mnt/build/llvm/next217-closure-20261024/MAINTAINED-O1-RUNTIME.json`; extracted
guest output is in
`/mnt/build/llvm/next217-closure-20261024/maintained-extracted/maintained-results.txt`.
The three guest binaries match their host link products byte-for-byte:

| Fixture | SHA-256 |
| --- | --- |
| startup/thread | `6b3060268b536ca0aadfa49e94c382b877a1c907a0deb3bb3e3955a505733fd8` |
| allocation/port | `3688c167149bffaf096b6fa709335f4c1c98858851d21998023c03b0291e5cb0` |
| port state | `2407c270896aa378706aca2fea0b37d443a441eda6bec68c59ac31b3dcd7c90e` |

The extracted result is `MAIN-STATUS=0`/`MAIN-PASS`,
`ALLOCATION-STATUS=0`/`ALLOCATION-PASS`, and `PORT-STATUS=0`/`PORT-PASS`.
The full port-state binary was built from the separate
`/mnt/build/llvm/next217-closure-20261024/port-state-runtime.c`; its tested
nonzero-page-size check is now preserved in `libc-mach-compat-smoke.c` as code
12. This runtime did not use the optional original `IND_LIST`/`indr` target.

The maintained thread archive SHA-256 is
`f54c22a6f4f141432e2687ef68981808bcf7de636cdd133202fbe19fd9a3a9f5`; its O1
machine object SHA-256 is
`6ef1f5f6259e57cab0ab387a6031f8b15cbe7b1db13e78878d37b79e410b6603`. The
tested compiler source is `382b3da4738cbd4bf601838a6c382686a21a426b`. This
qualifies the bounded maintained component/raw-CSU closure only. It does not
qualify the historical final libc archive, original `IND_LIST`/`indr` recipe,
or the complete #217 runtime. No original-source patch or injected
initialization was used.
