# Original NeXT source builds

This standalone CMake overlay generates Ninja builds from an external NeXTSrc
archive. It does not modify, import, or invoke the archived makefiles. The
existing `../build-original.rb` entry point remains available for echo/wc.

Configure with the original NeXTSTEP 3.1 Developer SDK and canonical LLVM:

```sh
LLVM_SOURCE=/mnt/build/llvm/metachicken-source
OVERLAY="$LLVM_SOURCE/llvm/utils/nextstep/original"
BUILD=/mnt/build/llvm/nextstep-bringup/original-cmake/build
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_LEGACY_DIAGNOSTICS=ON \
  -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C "$BUILD" nextstep-original-utilities
ninja -C "$BUILD" nextstep-original-receipt
```

The target is M68040 with the NeXT soft-float ABI, GNU89, common symbols, and
writable string literals. `NEXT_LEGACY_DIAGNOSTICS` defaults to OFF. Explicitly
enabling it demotes only return mismatch, integer/pointer conversion, and
function-pointer compatibility diagnostics to visible warnings. It does not
make every historical C extension valid or prove that a program executes
correctly. Preserve strict-build logs when starting a new source group.

Executables are in `bin/`: echo, wc, diff, diffh, sort, tbl, dc, compress,
cat, head, tee, and uniq.
Each executable passes the maintained Mach-O/FVMLIB format checker after
linking. They link against the original SDK's fixed-VM shared runtime and the
toolchain's own compiler-rt archive. Input and output comparisons in an actual
NeXTSTEP guest are a separate acceptance gate.

`nextstep-original-receipt` hashes the archived sources (excluding Git metadata),
SDK headers/startup/runtime, toolchain binaries, build layer/format checker,
executables and component archives. Later invocations reject changes to source
or SDK content. Build directories must remain below `/mnt/build/llvm` and must
not overlap the archive, SDK, toolchain, or shared LLVM source tree.

`NEXT_OPTIMIZATION_LEVEL` defaults to `0`; use `0`, `1`, `2`, `3`, `s`, or `z`
for independent diagnostic configurations. dc disables strict aliasing because
its allocator intentionally overlays incompatible `blk`/`wblk` structure types.
Start acceptance at `-O0`, then validate `-O1` independently. Existing CMake
caches retain their selected level when the default changes.

Guest smoke checks pass for all twelve utilities at `-O0`, including table
processing compared with the installed tbl, dc arithmetic, compress/decompress
roundtrip, and tee's stdout and file outputs. These are bounded checks, not
complete utility acceptance. The indexed stack-store bug discovered by tbl is
tracked in [#84](https://github.com/ChickenParts/llvm/issues/84).
Higher optimization levels have their own acceptance gate; dc failed arithmetic
in the earlier `-O2` experiment even after disabling strict aliasing.

### M68040 signed division and remainder fixture (#113)

`nextstep-original-m68k-divrem` builds the bounded guest fixture in
`bin/next_m68k_divrem_smoke`. It exercises separate signed remainder,
quotient, combined quotient/remainder, and live-register-pressure functions
with runtime-selected inputs. The fixture compares each result with both
hardcoded expected vectors and explicit `__divsi3` / `__modsi3` calls. Its
link-map checker verifies those oracle symbols come from the toolchain's
compiler-rt archive and reports helper calls in each candidate function.

Build the shared-compiler baseline at `-O1` with:

```sh
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_OPTIMIZATION_LEVEL=1
ninja -C "$BUILD" nextstep-original-m68k-divrem
```

Run the linked M68k executable in the NeXTSTEP guest. Success returns status 0
and prints `LLVM-NEXTSTEP-M68K-DIVREM-PASS vectors=10 checks=110`. This
baseline build permits candidate functions to call compiler-rt, so it can
establish the runtime oracle before native lowering is available. For a
candidate compiler build, configure `NEXT_CLANG` to that compiler and set
`-DNEXT_M68K_DIVREM_REQUIRE_NATIVE=ON`; the same link-map checker then rejects
division/remainder helper transfers from any of the four candidate functions.
It also rejects indirect or otherwise unresolved control transfers, so those
cannot be mistaken for evidence of native lowering.

The vectors cover all signed operand combinations, non-power-of-two divisors,
`INT32_MIN` with divisors other than `-1`, and `INT32_MAX`. Division by zero and
`INT32_MIN / -1` are excluded because C signed division defines neither result;
the fixture makes no claim about those undefined cases.

Ninja tracks the compiler executable for each original object and the compiler,
linker, compiler-rt archive, and original SDK link inputs for executables. An
in-place shared toolchain update therefore rebuilds the affected objects and
links, rather than retaining outputs merely because command paths are unchanged.

## Larger diagnostic targets

Attempt all selected original units, including those that currently fail:

```sh
ninja -C "$BUILD" -k 0 next_libdb next_libm next_objc_runtime \
  next_libc_ansi next_libc_des next_libc_gen next_libc_inet next_libc_ns \
  next_libc_net next_libc_stdio next_libc_next_gen next_libc_next_stdio \
  next_libc_next_ansi next_libc_next_sys next_libc_compat_41 \
  next_libc_compat_sys5 next_libc_gnu next_libc_rpc next_libc_yp \
  next_libc_internat next_libc_netinfo next_libc_mach
```

These archives are excluded from the default build and use distinctive
`libnext-original-*` filenames in `lib/`. The three full-library lists cover
11 libdb C files, 30 libm IEEE C files, and 17 Objective-C runtime units
(including dispatch assembly). Nineteen libc component lists cover 372 C files.
The NetInfo and Mach targets stage their archived RPCGEN/MIG inputs and check
generated-output provenance and original archive order. The native-host MIG
adapter fixes Mach message sizes to the 32-bit NeXT m68k ABI; its target-compiled
layout fixture and the generated `task_threads` OOL reply literal are checked
alongside both groups at O0 and O1 with:

```sh
ninja -C "$BUILD" nextstep-test-original-libc-generated
```

The next/sys archive target covers its four C support files only. The separate
`nextstep-original-libc-next-sys-asm-archives` target checks and archives all
127 historical assembly units as independent STD and PROF Mach-O archives.
The bounded `nextstep-original-libc-next-sys-asm-guest` target links a small
fixture against the STD archive, the SDK import archive, and driver-queried
compiler-rt builtins. These component archives and the fixture do not represent
a complete or replacement libc.

### Original libc/next/sys assembly archives and guest fixture

The archived `libc-34.1/libc/next/sys/Makefile` lists exactly 127 `SFILES`;
the complete ordered list is tracked in `libc-next-sys-sfiles.txt` and is
compared with the read-only source archive. `libc-next-sys-source-sha256.txt`
pins every source unit. The gate checks the historical `.s.o` recipe
(`$(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER`, then `$(AS) x.s -o $@`) and
keeps the recipe's profiles distinct: STD uses `-O -g`; PROF uses `-O -pg` and
also defines the archived `PROF` conditional explicitly because Clang does not
define it merely from `-pg`. Both archives contain 127 units in manifest order;
the original `lorder | tsort` archive sort is not claimed. Profiling counter
paths and their local BSS symbols are checked, but PROF guest runtime behavior
has not been exercised.

The fail-closed syntax adapter covers all 127 source units in both profiles.
It uses an output-only `<next/syscall_sw.h>` shim to the SDK's M68k-only
`<mach/m68k/syscall_sw.h>`; the generic Mach syscall header would add unrelated
kernel stubs. It recognizes the archived `_ name` symbol form, Motorola
operands, MOVEM masks, and the original data directives, and rejects unknown
syntax. The two historical `+4` address-register operations are expressed as
`ADDA.L #4,An`; this preserves their address result and condition codes because
ADDQ to an address register operates on the full register without changing
condition codes, as does ADDA. In the original `__GNU__` source branch,
SIGTRAMP already spells its four 68881 save/restore operations as
`.long 0xf227e003`, `.long 0xf227bc00`, `.long 0xf21f9c00`, and
`.long 0xf21fd0c0`; the adapter preserves these numeric directives unchanged.
Each profile's `llvm-objdump --macho --full-contents` output checks the exact
bytes. The normal disassembler warns that these FPU words are invalid
instructions, so the checker does not treat their failure to decode as an
omitted instruction or claim native FMOVEM mnemonic support.

Each object is assembled for M68040 and checked for syscall numbers,
argument-register loads, trap-4 carry/error paths, `cerror` relocations,
arity-specific save/restore encodings, and CPU subtype. `STD` and `PROF`
archives are written under `profiles/STD` and `profiles/PROF` in the build
tree. The guest fixture calls `getpid`, `write`, `open`, `read`, and `close`
through volatile function pointers, round-trips a file, and checks that a
failing `open` sets `errno`. Its post-link checker verifies the link-map
definitions came from the corresponding `getpid.o`, `write.o`, `open.o`,
`read.o`, `close.o`, and `cerror.o` members of the STD archive, and verifies
the archive's 127 members against the manifest. Static link acceptance does
not claim guest execution; the expected output is
`LLVM-NEXTSTEP-LIBC-NEXT-SYS-SMOKE-PASS checks=11`.

Build the archives and the guest executable with these maintained Ninja
targets:

```sh
ninja -C "$BUILD" nextstep-original-libc-next-sys-asm-archives
ninja -C "$BUILD" nextstep-original-libc-next-sys-asm-guest
```

### Original libc/next/csu startup object

The `nextstep-original-libc-csu-objects` target pins the archived
`libc/next/csu/Makefile`, `crt0.s`, and `init_shlibs.c`, preprocesses `crt0.s`
with the original `-DCRT0 -DASSEMBLER` defines, translates only its active
Motorola syntax into build-tree LLVM MC input, assembles it, and compiles
`init_shlibs.c` with the overlay's M68040 common soft-float compile policy. It
strips exactly seven obsolete `.stabs` records from the
preprocessed assembly and gates the 29 active instructions, text/data section
sizes and original alignments (2-byte text, 4-byte data), `__fvmlib_init0/1`
boundaries, `start`, `environ`, `NXArgc`, `NXArgv`, and `__init_shlibs` symbols.
The original `asll` operation remains `asl.l`, and the object disassembly gate
rejects `lsl.l` in its place. Native ASL support in LLVM MC is required. The
original source tree and SDK remain unchanged. `NEXT_LIBC_CSU_MC` and
`NEXT_LIBC_CSU_OBJDUMP` default to the shared toolchain's binaries and can
point to an isolated candidate build when testing new assembler/disassembler
support.

```sh
ninja -C "$BUILD" nextstep-test-original-libc-csu-adapter
ninja -C "$BUILD" nextstep-original-libc-csu-objects
```

`nextstep-original-libc-csu` performs the original relocatable combine as a
true M68k `MH_OBJECT`, checks its retained common and unresolved symbols,
FVMLIB boundary sections, and startup relocations, then links that object with
small `_main` and `_exit` stubs into an ordinary static executable. This proves
that the startup object can pass through a later final link without requiring
those symbols during `-r`. The bounded linker implementation accepts regular
`__TEXT` and `__DATA` object sections and explicitly rejects unsupported
partial-link inputs. This CSU-only checkpoint is separate from the combined
archive and shell acceptance gates below.

### Combined original `libc_static.a`

`LibcArchiveTargets.cmake` reconstructs the historical STD archive as
`$BUILD/lib/libc_static.a` and exports it to CMake consumers as
`next_original_libc_static`. Its manifest checks the ordered C and assembly
recipes and archived composition tools for all 22 groups. It pins the original
`libc/gen/Makefile` `genlib`, `genlib_p`, and `genlib_s` archive recipes,
including the two `debug_malloc.o` removals for STD/PROF and its retention for
SHLIB. The combined STD archive verifies the full gen component archive, then
omits only `debug_malloc.c.obj` before computing the original `lorder | tsort`
order. It records the omitted member's hash and the recipe fingerprint; the
component archive still contains the compiled object for other profile use.
The builder validates
component member lists, extracts them in historical order, ports the original
`lorder | tsort` ordering, derives `IND_LIST` through the original CRT0 and
`ANSI_TEST.c` partial link, and emits the Mach-O indirect-symbol members before
the final archive. The ANSI test is compiled at `-O0 -femit-all-decls`; before
the partial link, the helper derives every parenthesized function designator
from the archived source and requires its undefined symbol in `ANSI_TEST.o`.
The receipt records the source hash and all 141 required symbols. This retains
the declaration checks inside unused static functions, including `_atexit`, so
their references correctly cancel against the original archive during
`IND_LIST` generation. The bounded `indr` port rewrites only matching `N_EXT`
symbol names in 32-bit big-endian M68k Mach-O objects; local and STAB names,
nlist ordering, and relocation referent indices are preserved. Generated alias
objects follow the archived `indr.c` layout: one `LC_SYMTAB`, no sections, and
`N_INDR` before its target `N_UNDF`, with the original string-table ordering
and offsets. The builder validates those header, command, nlist, and
string-table fields, and `llvm-readobj` checks the format. Its synthetic
translation self-test covers a local and external symbol with the same
spelling, STAB entries, undefined symbols, and relocation references. Valid
LLVM-generated `MH_OBJECT` members without an `LC_SYMTAB` are copied
byte-for-byte and listed in the receipt as a modern LLVM compatibility path.
The archived `cc-31.1` `indr.c` instead rejects an object with no symtab load
command; this pass-through is an explicit deviation for those empty generated
units, not a claim about historical `indr` behavior. The receipt identifies
each such member under `indr_symbol_less_members` and records the policy. The
builder also generates `libc_vers.o`. CMake tracks whether the optional
`save/gnusoftfloat.o` input appears; it is absent in this source archive and
recorded as absent. When present, the combined archive depends on it so the
receipt is refreshed if that historical input is later added or changed.

Run the recipe checks and archive build with:

```sh
ninja -C "$BUILD" nextstep-test-original-libc-static-rebuild
ninja -C "$BUILD" nextstep-original-libc-static-archive
```

The imported target and archive are prerequisites for the native-static shell
link. The native-static shell uses `NEXT_LIBC_STATIC_CRT0`, generated by
`nextstep-original-libc-csu-indirected` after the archive receipt has supplied
the derived `IND_LIST`. This output-only step reproduces the archived
`libc/next/csu/Makefile` install rule `indr -n $(INDRFILE) input x.o; mv x.o
input`: it rewrites matching external names in combined `crt0.o`, while `-n`
suppresses creation of additional alias objects. The raw combined CRT0 remains
the input to `IND_LIST` derivation, so the generated startup object cannot feed
back into the list it consumes. Its receipt pins the raw object, archive receipt,
IND_LIST, adapter, and archived CSU Makefile/`indr.c` hashes. In particular,
the original CRT0's `_environ` definition becomes `__environ`, matching the
translated libc and shell references. The shell link also passes the maintained
compiler-builtins archive explicitly after `libc_static.a` while using
`-nostdlib`; it does not import SDK `libsys_s.a`.

The derived list is the result of the archived ANSI_TEST/CRT0/archive partial
link. It has 204 names, while checked-in `libc/IND_LIST` has 219; the archive
receipt records the sorted difference. The checked-in list's additional names
are `PORT_ENABLED`, `bcopy`, `bootstrap_port`, `condition_spin_limit`,
`cthread_stack_base`, `cthread_stack_mask`, `initial_stack_boundary`,
`malloc_lock`, `mutex_spin_limit`, `name_server_port`, `sigcatch`,
`sys_errlist`, `sys_nerr`, `vm_page_size`, and `xxx_environment_port`.
The checked-in file is diagnostic only and does not override the source-derived
list or add unrelated names to the reconstructed archive. The source-derived
204-name list is identical in the fresh O0 and O1 builds.

### Original Bourne shell static link and guest acceptance

`nextstep-original-shell` links the staged `sgcmds-18/bin/sh` objects against
the rebuilt `libc_static.a` and the compiler-rt archive queried from the
selected Clang toolchain. With `-nostdlib`, the link order is the original
startup object translated after `IND_LIST` generation, shell objects,
`libc_static.a`, then compiler-rt; it does not add the SDK `libsys_s.a` import
archive. The link sets the executable entry to CRT0's `start`, which processes
NeXT's kernel argc/argv/env stack before C `main` can run. The post-link gate
checks that the M68k `LC_UNIXTHREAD` program counter equals the linked `start`
symbol, guarding against the linker's default `_main` entry. The raw combined
startup object remains an input to the libc archive
recipe, which derives `IND_LIST`; the shell then uses the separate `indr -n`
output so its startup symbol references match the aliases applied to libc
objects.

Build the candidate with:

```sh
ninja -C "$BUILD" nextstep-original-shell
```

The post-link format check and entry-point check verify the built Mach-O
metadata. Run `ninja -C "$BUILD" nextstep-test-original-shell-entry` to rerun
the entry-point check on an existing binary. On canonical/shared compiler
`d4a79de91146`, focused compiler regressions pass 291/291 and the shared
regression batch passes 457/457. Fresh O0 and O1 archive/shell builds each
complete 462 Ninja actions; the full archive receipt records 546 object members,
204 aliases, and the 141 required ANSI references. The link check finds no
undefined symbols or FVMLIB command and verifies that `LC_UNIXTHREAD` enters at
CRT0's `start` symbol.

The rebuilt O0 and O1 shell binaries each pass all 16 guest checks with zero
failures and exit status zero. Neither binary received a post-link adjustment.
Evidence is under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-full-libc-acceptance-20261010/`,
including the frozen compiler-input receipt and O0/O1 result captures. Earlier
diagnostic PC/loop probes are not part of the production acceptance result.
These checks preserve the archived source, Makefiles, and SDK; guarded
compatibility adapters act only on build outputs.

The reconstructed archive is the historical STD output. The bounded gprof
startup/runtime path now has separate Ninja targets. `nextstep-original-libc-gcrt0-relocatable`
stages and assembles the original `GCRT0` startup, combines it with
`init_shlibs.o`, and applies the archived post-install `indr -n` rewrite using
the shared `IND_LIST`. `nextstep-original-libc-gmon-prof-runtime` reproduces
the original PROF `gmon.c` recipe without `-pg`, applies the pinned
`gmon.ex` `_mcount` to `mcount` rewrite, and checks the runtime's A6 frame reads.
The O1 aggregate startup/runtime target passed all 431 Ninja actions with the
accepted legacy-diagnostic profile; this includes the post-`IND_LIST` GCRT0
object gate. `test-libc-prof-runtime.rb` passes 14 tests with 59 assertions,
including a host-compiled C89 test of the guest `gmon.out` verifier, alongside
the CSU and `indr` adapter gates.

The linked fixture target, `nextstep-original-libc-prof-runtime-executable`,
uses that translated GCRT0 and uninstrumented gmon object, an instrumented
three-function caller, the rebuilt STD `libc_static.a`, and compiler-queried
builtins under `-nostdlib` with entry `start`. It does not link the SDK's
`libsys_s.a` or claim the full driver-selected `libsys_p.a` package. The
NeXTSTEP driver recipe in `cc-31.1/cc/config/tm-next.h` selects `gcrt0.o` and
`-lsys_p` for `-pg`, while `-p` is rejected. The root libc Makefile has no
combined `libc_p.a` recipe; the overlay does not synthesize one. On shared
compiler checkpoint `b21ab4fb12fe`, the caller gate confirms cc1 receives
`-pg`, emits three bare `mcount` relocations, and preserves all three A6 frame
prologues. The O1 bounded executable links successfully and its checker
verifies the `start` entry, no dynamic imports, and the original startup,
gmon, caller, STD archive, and queried builtins in the link map. Its receipt is
`/mnt/build/llvm/next82-prof-runtime-20261011/cmake-o1/libc-34.1-prof/libc-prof-runtime-validated.json`.
`nextstep-original-libc-prof-gmon-output-probe` builds a separate verifier with
normal translated CRT0, the STD archive, and queried compiler builtins. Run
`libc-prof-runtime` first, then `libc-prof-gmon-output-probe` in the guest. The
second program reads the first run's `gmon.out` without starting profiling
again; it reports `PROF-GMON-OUT-PASS` with the text range, number of validated
raw arcs, and the first arc's nonzero count on the serial console. Its checks
match the Ruby `nextstep-test-original-libc-prof-gmon-output` target, which can
also validate a copied file. The verifier's O1 executable passes its
format/entry/map/no-mcount checks at
`/mnt/build/llvm/next82-prof-runtime-20261011/cmake-o1/bin/libc-prof-gmon-output-probe`.
The root-owned O1 guest run passes both programs and the saved-file recheck:
`prof_status=0`, `gmon_status=0`, and `saved_gmon_status=0`. The verifier
reports `low=0x0000240c`, `high=0x000129cc`, three complete nonzero in-range
arcs, and first count 1; the gmon file is 33,552 bytes. Renaming the default
`gmon.out` makes the no-argument verifier fail with status 1, while checking
the saved file succeeds. Evidence is in
`/mnt/build/llvm/next82-batch-20261011/profile-acceptance.json` and the
`profile-result.png` / `profile-saved-result.png` captures. This accepts the
bounded GCRT0/gmon/caller/STD-libc fixture; the full driver-selected
`libsys_p.a`, the full PROF C pool, and broad runtime coverage of the remaining
libc components remain open.

### Original objc-34 archive link fixture

Build the 17-unit archive and its archive-backed link candidate at O0 with
the original SDK import archive:

```sh
ninja -C "$BUILD" nextstep-original-objc-fixture
```

The fixture uses the normal `m68k-next-nextstep` Objective-C driver default,
which emits the fragile NeXT runtime metadata. It links `libnext-original-objc.a`
before the SDK `libsys_s.a` import archive and compiler-rt, preserving the SDK
`crt0.o` while disabling implicit libraries; the SDK archive imports the
fixed-VM `libsys_s.B.shlib`. The link checker requires both dispatch definitions to
come from the archive's `objc-msg.s.obj`, and maps `+[Object new]`,
`+[Object alloc]`, `-[Object init]`, `-[Object self]`, `-[Object perform:]`, and
`-[Object free]` back to its `Object.m.o`. It also checks the fixture's old-
runtime metadata sections, dispatch call relocations, and two 32-bit integer
arguments in the M68k stack slots. The separate archive checker verifies the
assembly dispatch stack/register behavior.

The output-only adapter preserves two runtime data conventions used by the
pinned NeXTSTEP 3.1 SDK. When `__selector_strs` exists, selector initialization
keeps the original range-based path. If it is absent, the adapter requires
`__runtime_setup` and `__meth_var_names`, validates the 821-bucket frozen
selector table, every node and bucket link, and every NUL-terminated key before
initializing without a fabricated selector range. Selector membership then
uses frozen-key identity; a real non-key string from the same pool is checked
and must remain unmapped.

Clang's `__OBJC,__cls_refs` slots contain class-name pointers, while the older
runtime expects class records. After it builds the class registry, the adapter
validates the `__TEXT,__cstring` or `__OBJC,__class_names` entry and replaces
each name pointer with its registered class record before selector setup,
categories, or `+load`. Existing class-record references stay unchanged after
membership in module definitions and section bounds is verified. The bounds
use objc-34's 36-byte prefix through `cache`; the SDK header's appended
`protocols` member does not enlarge the historical minimum. Class lookup uses
the no-warning registry function so validation cannot call an application
class handler. Malformed, truncated, unterminated, or unresolved metadata fails
with an Objective-C runtime diagnostic.

The guest oracle is exit status 0 and
`LLVM-NEXTSTEP-ORIGINAL-OBJC-PASS checks=6`. Its six checks cover nil dispatch,
allocation through `Object`, `self`, a runtime selector through `perform:`, an
override calling `super`, and a two-argument method call. Building and linking
do not validate runtime behavior; guest execution against the original SDK
runtime remains a separate acceptance step.

Build a supplemental timing oracle with
`ninja -C "$BUILD" nextstep-original-objc-load-fixture`. Its child class sends
to its compiler-generated class reference from `+load`, prints
`LLVM-NEXTSTEP-ORIGINAL-OBJC-LOAD-PASS before-main`, and then prints a distinct
main marker. Guest acceptance requires status 0 and both markers in that
order. This keeps the original six-check fixture source unchanged while
checking that class references are mapped before load methods run.

Run `ninja -C "$BUILD" nextstep-test-original-objc-adapter` to verify the
fingerprinted staging inputs and guarded transformations. The Ruby test
compiles and runs the extracted staged validation helpers with host Mach/runtime
stubs and host-native class records. It exercises helper control flow and
bounds, but does not validate target field offsets or pointer layout. The cases
include 36-byte terminal and truncated class records, 40-byte SDK and 48-byte
Clang records, pre-resolved references, both accepted class-name pools,
interior, unterminated, and selector-only pointers, frozen table bounds, and
positive/negative selector-key membership. The guest fixtures remain the
target 32-bit M68k layout, ABI, and initialization-order gates.

On 2026-10-05, the maintained `-O0` build using shared compiler 830f0598a30b
passed both fixtures in the pinned NeXTSTEP 3.1 guest with status 0. The original
six-check binary SHA-256 is
`50546a87cf3ceb4aa7ee61778b456655695cacf4a89a1006e381cb6553e345aa`;
the `+load` binary is
`6ced789d8d4ba381052e819d088f0042f3076ddd59b743431c4ebd8c7cd3fe6b`.
Evidence and input receipts are under
`/mnt/build/llvm/nextstep-bringup/objc-93-maintained-20261005/`. These bounded
fixtures do not establish acceptance of all Objective-C applications or APIs.

Header mappings use unchanged original SDK headers: the older diff sources'
`sys/loader.h` name maps to `mach-o/loader.h` in a build-directory include
overlay; Objective-C sources also search the SDK's objc/mach/mach-o namespaces.
cat searches the SDK's mach namespace for its original `<mach.h>` include.
`dbLock.c` receives an explicit original `errno.h` declaration that its older
transitive includes assumed. libc components use their archived public headers.
No host system headers or invented runtime stubs substitute for missing inputs.

### Original libc ANSI archive and fixture

`next_libc_ansi` preserves the exact 42 `CFILES` entries and order from the
archived `libc-34.1/libc/ansi/Makefile`. Its two build-only source adaptations
are fingerprinted under `<build>/libc-34.1-ansi-compat`: `localeconv.c` drops
only its unused private `<libc.h>` include, which pulls a removed
`sys/time_stamp.h`; `strftime.c` drops only its obsolete
`"strftimeprivate.h"` include, which redeclares eight cache arrays that this
source defines locally. The helper records source/header/output SHA-256 values
and rejects unexpected input bytes or staging paths. The archived files and
Makefiles remain unchanged.

The archive can be built without a guest runtime input. The guest fixture uses
the SDK's original `usr/lib/libsys_s.a` import archive by default; select it
explicitly when configuring a build:

```sh
cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
  -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm \
  -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31/usr/lib/libsys_s.a \
  -DNEXT_LEGACY_DIAGNOSTICS=ON -DNEXT_OPTIMIZATION_LEVEL=0
ninja -C "$BUILD" nextstep-original-libc-ansi
```

If that archive is absent or lacks valid `__.FVMLIB` metadata, CMake reports
that the executable fixture is disabled while keeping the 42-unit static
archive target available.

The fixture uses `-nodefaultlibs`, preserving the normal SDK `crt0.o` startup
while passing the selected `libsys_s.a` and the compiler-rt archive queried
from the canonical runtime Clang explicitly. This retains the SDK host
archive's original initialization and indirect-symbol contract. A direct link
against the matching `/usr/shlib/libsys_s.B.shlib` passed format checks but
trapped with `Floating exception` in CRT startup before `main`; it is a
format-only probe, not a guest acceptance route. The selected SDK archive,
Clang, linker, and compiler-rt are recorded by `nextstep-original-receipt` and
tracked as Ninja link inputs.

`libc-ansi-smoke.c` exercises C-locale `localeconv`, category-independent
`setlocale` transitions, the archived `strftime` directive and buffer-boundary
behavior, `strtol` end pointers and 32-bit overflow, and `strstr` including the
archive's empty-needle quirk. Its post-link checker requires global code
definitions for the five called functions, verifies all 42 archive members
against the original Makefile, and checks that each required member appears in
the link map. O0 and O1 fixture links now pass those format and provenance
checks with the SDK import archive. The import-archive startup control exits
zero in the pinned guest. The O0 and O1 ANSI fixtures each passed all 32 checks
in that guest with status 0; the corrected staged diagnostic also reached its
final marker and exited 0. The accepted O0 executable is 72,424 bytes with
SHA-256 `345f5051367e414d6e5cfb3b7a41a8b47929afd9bc64d0780e377691826e6dd9`;
O1 is 72,336 bytes with SHA-256
`4f8eceb179d11e95d68eff81a26db077e350dcffeb088256ead83aee10325467`. These
hashes were unchanged after the final linker rebuild. These results validate
this bounded ANSI component and its selected SDK ABI, not a complete
replacement libc.

### Original libc inet archive and fixture

`next_libc_inet` follows the exact six `CFILES` entries and order in the
archived `libc-34.1/libc/inet/Makefile`. The archive checker pins that recipe
and requires generated members to remain in the same order. The original
sources and Makefile are compiled directly from the read-only source archive;
no source adapter or SDK replacement is used. The selected
`NEXT_OPTIMIZATION_LEVEL` is independently tested at O0 and O1. These are
component compiler profiles, not the root Makefile's separate STD/PROF archive
assembly and `lorder | tsort` merge.

Build the component and its bounded fixture:

```sh
ninja -C "$BUILD" nextstep-test-libc-inet-archive
ninja -C "$BUILD" nextstep-original-libc-inet
```

The fixture calls all six original routines. It checks dotted, two-part and
three-part address parsing, mixed hexadecimal/octal input, formatting through
`inet_ntoa`, invalid extra components, class A/B/C network and local-host
extraction, and construction of class A/B/C addresses. The post-link gate
checks the six global definitions and requires all six matching `.c.obj`
members from `libnext-original-libc-inet.a` in the SDK-linked map. The SDK
`libsys_s.a` import archive supplies remaining runtime functions such as
`sprintf`; compiler-rt remains an explicit link input. Archive and executable
format/link provenance checks are not guest execution acceptance. Root
coordinates the separate guest run for this fixture.

On 2026-10-07, O0 and O1 archive and fixture links passed with shared Clang
source revision `a7ee60c0b9f5` (Clang executable SHA-256
`3c6e17557151a18c7329de0217021aad536d259fab2d282f7d66b51242592588`). The
Ruby recipe/member tests pass ten cases in each build. The O0 archive and
fixture hashes are `fdfa8e30023a9a0de160297cee5da3249d357105e1a91fda931274aec5dd8d67`
and `1c16db8585582770863f1fde35f7e26ffa7b6a2c3caeef60378a4fbdbfab3ff1`;
the O1 hashes are `88ec6a051762c50db33a391a0931ce3f00238d43578308a75db89fe6977de5a9`
and `2d2317924f3e50079e9b74723674806c3da9faef2e96328a63d2751ef5366297`.
Original K&R prototype and trailing-`#endif` warnings remain visible under the
strict GNU89 build. Root independently rebuilt both profiles and executed them
in a fresh guest on an isolated copy-on-write disk. Both fixtures printed
`LLVM-NEXTSTEP-LIBC-INET-SMOKE-PASS checks=18` and returned status zero.
The original disk and ROM were unchanged, and the guest was stopped cleanly.
Evidence: `/mnt/build/llvm/nextstep-bringup/guest-runs/next82-inet-20261007/`,
including pinned fixture hashes, launch inputs, packet capture, screenshot,
and `result.json`. This accepts the inet component, not the combined libc.

### Original libc DES and Xerox NS archives and fixtures

`next_libc_des` and `next_libc_ns` are separate component archives built from
the exact ordered `CFILES` entries in the original `libc/des/Makefile` and
`libc/ns/Makefile`: `des_crypt.c des_soft.c` and `ns_addr.c ns_ntoa.c`.
The archive checker compares each live Makefile recipe against those pinned
lists and verifies the resulting archive member order. `des_soft.c` includes
the original `softdesdata.c` table data; that include is tracked as an input,
not treated as a third archive member. NS uses the matching original
`NeXTMach/mk-108.1/netns/ns.h` directly. NS compiles those sources unchanged.
DES uses `prepare-libc-des.rb` to generate a build-only copy of `des_soft.c`:
the archived round helpers pass output halves by value, and expansion table 2
reads byte 0 instead of byte 2. The adapter makes the round outputs pointers,
makes their caller state addressable, and corrects the table index. It pins all
six source/recipe input hashes and preserves the original files. The maintained
`nextstep-test-libc-des-adapter` target checks staging, source preservation,
input mutation rejection, idempotence, and output location guards (25 checks).

Build the recipe checks, component archives, and SDK-linked fixtures at each
selected `NEXT_OPTIMIZATION_LEVEL`:

```sh
ninja -C "$BUILD" nextstep-test-libc-des-adapter nextstep-test-libc-ns-des-archives
ninja -C "$BUILD" nextstep-original-libc-ns nextstep-original-libc-des
ninja -C "$BUILD" nextstep-test-libc-ns-des-links
```

The NS fixture exercises decimal network notation, dotted and colon-separated
host notation, socket parsing, network/host byte order, formatter output, and
the all-zero address. The DES fixture checks the original 7-bit table behavior
of `des_setparity`, standard ECB and CBC encrypt/decrypt vectors with their
respective keys, the software fallback when hardware is requested, and invalid
block lengths. The post-link checks require `ns_addr` and `ns_ntoa` from their
matching NS members, and `cbc_crypt`, `ecb_crypt`, and `des_setparity` from their
matching DES members in the SDK-linked maps. `nextstep-test-libc-ns-des-links`
rechecks both current maps and rejects SDK-owned symbols or symbols attributed
to the wrong archive member. The SDK `libsys_s.a` import archive and compiler-rt
remain explicit runtime inputs. Archive, link-map, and file-format checks do
not establish guest execution acceptance. Root's first guest run accepted the
NS O0 and O1 fixtures at 16 checks each; the DES fixture is being rerun after
the test-vector correction described below.

On 2026-10-07, both profiles built and linked with shared Clang source revision
`9a56f351eb9dd2aae817faeb6cbe4cf0bac7b84a` (Clang SHA-256
`93848077419e40e8c0bc739b456409a037dee8a773ee35bd318c338e21a211c5`). The
initial O0 archive hashes are NS `3a0072c2d2476ea0754da40fae51b9b39a5cbd9aff76ce157464576c525f654c`
and DES `b60c75ebc809c3651f9dcd858a84f065add0e4889ced44bcd06be0aa6c337d7c`;
fixture hashes are NS `1645140aba9d370b8db957758b6ef345225a28cb91b2a6d29577895aaa566f6f`
and DES `21665e30289cf037e7c8aca2565eb78e9b56b58823ba2232baac401c372c4065`.
The initial O1 archive hashes are NS `cbda71a3e0074121cb5fbf35d655fab3884688ad3be06535d2d5c77609cc6848`
and DES `f7fac96703c840b170bc991342a838cc9f09fdc787ab82d23bea6b6271badac3`;
fixture hashes are NS `6b3695b0453f2370609cc431e093c6c5dad0cfe69839521eddee86c67a39a1ec`
and DES `78669a6b819a579749c52e88d01a82fb687f8342198840af805a01f9e695b8ba`.
The corrected DES fixture hashes are O0
`5a4e288a38376a360b4915003eedc0d40cf0e3e4b9e8e560980a658ada98aece` and O1
`25b3638a954b90486cc88b0eff9624211508f89a48c758c297a51beaee372593`; the NS
fixture hashes are unchanged. Archive tests pass 14 checks and the new current-map
plus negative-attribution tests pass six checks in each profile. Historical K&R and header-format
warnings remain visible; no archived source or SDK input was changed. The first
DES guest fixture failed checks 2, 4, 8, 10, and 11 because the test applied
the original 7-bit `des_setparity` table to its full-width ECB vector key, then
used that ECB key for a CBC vector published with a distinct key. The fixture
now keeps the vector keys intact and tests the original parity-table behavior
separately. Ruby OpenSSL's legacy provider verifies both hardcoded ciphertexts.
The first guest capture and screenshot remain preserved under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-ns-des-20261007/`; corrected
DES vector failures persisted after correcting the keys; independent source and
object review isolated the two archived implementation defects repaired by the
adapter above. A fresh guest then passed all four maintained fixtures: NS 16
checks and DES 17 checks at both O0 and O1, each with status zero. Accepted DES
fixture hashes are O0 `3397738b9299bea07273e75f2dbf487c82a90d1cb505098ba3421db4ba3d9b72`
and O1 `b9bd65ff2b0e04ab27fc65a91520d82dfe4dbd20ecb9e4b964e11b4c7b69af13`.
Launch hashes, immutable binaries, screenshot, packet capture and result receipt
are frozen under `guest-runs/next82-ns-des-adapted-20261007` in
`/mnt/build/llvm/nextstep-bringup`; the disposable guest was stopped cleanly.
This accepts the component fixtures, not the combined libc. Stable initial
fixture copies and their maps are preserved under
`/mnt/build/llvm/next82-libc-ns-des-20261007/evidence/stable/`.

### Original libc stdio archive and fixture

`next_libc_stdio` follows the exact 38 C source entries and order in the
archived `libc-34.1/libc/stdio/Makefile`. For `exit.c` and `fread.c`/`fwrite.c`,
strict compilation exposed two source/header issues: the original `exit.c`
definition uses `void` while the public NeXT header declares `volatile void`,
and the read/write sources use cast-as-lvalue pointer advances that Clang does
not accept. The
`prepare-libc-stdio.rb` helper stages only those three sources under
`<build>/libc-34.1-stdio-compat`. It fingerprints the exact Makefile, affected
sources, public headers, helper and staged outputs; it aligns `exit` with the
header and rewrites the unsupported pointer updates with equivalent byte
advances. Clang's qualified-void warning remains visible for the NeXT header's
`exit` declaration. The archived sources, SDK and Makefile remain unchanged.

The strict build also stops at `findiop.c`'s implicit-int `f_prealloc` with an
empty `return`. The selected legacy-diagnostics build demotes that
return-mismatch to a visible warning; other historical no-return and
no-prototype warnings remain visible. These diagnostics do not change those
functions' declarations or return behavior. Build the archive and fixture at
independent optimization levels with the SDK import archive selected:

```sh
OVERLAY=/mnt/build/llvm/metachicken-source/llvm/utils/nextstep/original
SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc
SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31
TOOLCHAIN=/mnt/build/llvm/metachicken-llvm
for level in 0 1; do
  BUILD="/mnt/build/llvm/nextstep-bringup/stdio-20261002/o$level"
  cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
    -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
    -DNEXT_SOURCE_ROOT="$SOURCE_ROOT" -DNEXT_SYSROOT="$SYSROOT" \
    -DNEXT_TOOLCHAIN="$TOOLCHAIN" \
    -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE="$SYSROOT/usr/lib/libsys_s.a" \
    -DNEXT_OPTIMIZATION_LEVEL="$level" -DNEXT_LEGACY_DIAGNOSTICS=ON
  ninja -C "$BUILD" nextstep-original-libc-stdio
done
```

`nextstep-original-libc-stdio` builds `lib/libnext-original-libc-stdio.a` and
`bin/next_libc_stdio_smoke`. The fixture writes and reads `BUFSIZ + 1` binary
bytes through the archived `fopen`, `fwrite`, `fclose`, `fread`, `fgetc`,
`puts`, and `exit` paths. Its link checker verifies all 38 archive members
against the original Makefile, seven global code definitions in the executable,
and ten required local archive members in the link map. For every required
definition it matches the final symbol's map index to its unique defining
archive member; `fclose` must come from original `flsbuf.c.obj`, so an SDK-only
definition does not pass. It links with `-nodefaultlibs`
while preserving the SDK `crt0.o`, explicitly passes the SDK `libsys_s.a`
import archive, and uses the compiler-rt archive selected by the toolchain
Clang query. Run the fixture in the pinned guest with a writable path, for
example `next_libc_stdio_smoke /tmp/next-libc-stdio.dat`; acceptance requires
exit status 0 and `LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-PASS checks=9`. O0 guest
execution passes all nine checks with status 0; the output file is 1,025 bytes,
and the no-argument control prints its argument failure and exits with status 2.
After the M68k division encoding fix (#92), the O1 fixture rebuilt with shared
compiler commit `c59226cbf816` and passed all nine guest checks with status 0
on 2026-10-05. The accepted binary is 37,072 bytes with SHA-256
`0d97ec4997ff21b9e1915f0b830bdca611eb23645ed13e2ae9521608127ec8bd`.
Both optimization levels pass their separate compile and link checks. This is
bounded stdio fixture acceptance, not acceptance of the complete libc.

### Original libc/gen archive

`next_libc_gen` and `nextstep-original-libc-gen` build the original
`libc-34.1/libc/gen` CFILES recipe as a static archive. The guarded
`prepare-libc-gen.rb` adapter checks that the CMake list exactly matches all
71 Makefile entries, fingerprints every source unit and selected header, stages
source copies, and verifies the archive contains one member for every recipe
unit. `test-libc-gen-adapter.rb` checks recipe tampering, staged-output
stability, the exact source edits, and byte-identical SDK header aliases.

The gen-only overlay repairs old private Mach include names with copies of 21
corresponding SDK headers. It also aligns the conflicting `abort` qualifier in
a staged `libc.h`; repairs internal helper and public function declarations in
`getenv`, `getgrent`, `getpass`, `getpwent`, `getusershell`, `qsort`, `random`,
`syslog`, and `usleep`; matches `NXNameZone` and the cthreads callback to their
selected declarations; and translates one Motorola-style inline assembly
instruction in `debug_malloc.c` to the equivalent GNU M68k spelling. Only
staged copies change. Strict diagnostics remain enabled, with historical
warnings visible.

The staged `random.c` gives `initstate`'s undersized-state error path the
documented old-state-pointer return. The original path has a bare `return;`
despite its `char *` declaration; the adapter returns the already saved
`ostate` and leaves the active generator state unchanged. The same guarded
adapter supplies the missing `n` argument to the original error diagnostic.

O0 and O1 builds compile all 71 units and pass the archive-member gate. With
the SDK import archive configured, `nextstep-original-libc-gen` also links
`next_libc_gen_smoke` and verifies that qsort, initstate, random, strcasecmp and
swab come from the original archive. Both fixtures passed all 16 checks in the
disposable NeXTSTEP 3.1 guest with exit status zero. This accepts those five
entry points, including rejection of an undersized random-state buffer; the
remaining libc functions and complete libc runtime require further acceptance.
Evidence is under `/mnt/build/llvm/nextstep-bringup/next82-userland` and
`guest-runs/next82-20261006/gen16-results.png`.

### libdb bounded compatibility recipe and guest fixture

`libdb-25` keeps its exact historical eleven `CFILES` in `next_libdb`
(`EXCLUDE_FROM_ALL`, archive `lib/libnext-original-db.a`). The archived
sources stay read-only. CMake runs the checked-in `prepare-libdb.rb` helper,
which fingerprints those eleven source files, `db.h`, `defaults.h`,
`internal.h`, and `libdb-compat.patch`, then stages that bounded set at
`<build>/libdb-25-compat`. When inputs are unchanged the helper verifies the
staged contents and returns without touching timestamps. Otherwise it applies
the patch in a temporary directory, verifies that only the exact expected
macro edits occurred, and updates only changed staged files. The helper
rejects overlapping source/output paths and symlinks along input and output
paths. The patch replaces only the exact `internal.h`
`_dbSetLen(x,y)`/`_dbGetLen(y,x)` GNU lvalue-cast expressions with ordinary
`(x)`/`(y)` lvalues; the 16-bit `u_short` reads/writes and `+= SS` pointer
advances are preserved. Every libdb translation unit is compiled with an
explicit `-include errno.h` from the original SDK, since the old SDK supplied
`errno` transitively (previously seen as undeclared `errno` in `db.c`,
`dbInit.c`, `dbUnlink.c`, and `dbLock.c`).

Build the library and fixture separately:

```sh
ninja -C "$BUILD" nextstep-original-libdb
```

`nextstep-original-libdb` builds `next_libdb` and the guest-runnable
`next_libdb_smoke` fixture (`bin/next_libdb_smoke`, from the maintained
`libdb-smoke.c`, public `db.h` include path, explicitly linked to
`next_libdb` and `next_original_policy`). The fixture passes the existing
post-link Mach-O/FVMLIB format check. Run it in the guest with a database
base path:

```sh
next_libdb_smoke /tmp/libdb-smoke-db
```

It calls `dbCreate(base)` then `dbInit(base)`, stores/fetches an
embedded-NUL key/value through `Data`/`Datum` (`k`/`c` with `char *s` and
`unsigned short n` explicit lengths), overwrites/verifies it, checks a
missing-key `dbFetch` failure and `dbDelete` success plus missing-after-delete
`dbFetch` failure (`FAILURE=0`; successful buffered store/delete operations
may return a nonzero leaf-flag value such as `3`, rather than exactly `1`).
For each `dbFetch` the caller
sets `k.s` to a writable buffer holding the lookup key and `c.s` to an
adequately sized writable content buffer; the library copies into those
buffers and updates their lengths. It then stores 100 distinct records each
with an 80-byte content buffer, closes with `dbClose(db)`, reopens with
`dbInit(base)` using fresh key/value buffers, and fetch/compares every
record by length plus `memcmp`.

The maintained fixture passed at both O0 and O1 in the pinned NeXTSTEP 3.1
M68040 guest, printing `LLVM-NEXTSTEP-LIBDB-SMOKE-PASS bulk=100 value_len=80`
with exit status zero. Run with a fresh database base path, for example
`next_libdb_smoke /tmp/libdb-smoke-db`. The O1 baseline was the original-compatible
image SHA256
`65c09fc964e3e9a7c602c80101e934f27f4996506e7fb68b07d783752dea21e8`; the
guest run used `/tmp/libdb82-clean-db`. The leaf file grew from 8192 to 16384
bytes, confirming the split workload. This accepts the fixture's selected
operations and workload only, not the complete library or every database shape.

The accepted baseline retains the original `db.c::_dbHashKey` implementation.
Source review identified signed-long overflow and a depth-zero shift-width
concern in that routine on the 32-bit target. A separate experimental output
adaptation also passed this fixture, but is not part of the maintained recipe:
the clean baseline already passes, and broader workloads are needed before
changing or claiming the historical hash behavior.

The first larger pass exposes native FPU constraints, old GNU lvalue casts,
source/header declaration conflicts, missing private Mach headers, and legacy
assembler syntax. libm keeps its original source units, `IEEE`, `NeXT_MOD`, and
`INLINE_MATH` definitions. See
[source acceptance #82](https://github.com/ChickenParts/llvm/issues/82) and
[native FPU #83](https://github.com/ChickenParts/llvm/issues/83).

### Original libm and native-FPU guest fixture

`next_libm` contains the exact 30 C files listed by the original `libm-11` and
`IEEE` makefiles, compiled with `IEEE`, `NeXT_MOD`, and `INLINE_MATH`. The
common historical flags (M68040, GNU89, common symbols, writable strings, and
no builtins) are separate from the soft-float profile. All existing original
targets keep `-msoft-float`; libm uses it by default as well.

Two explicit CMake options select the experimental libm profile:

```sh
-DNEXT_LIBM_NATIVE_FPU=ON -DNEXT_LIBM_FPU_EMULATION=ON
```

Both options default to `OFF`. The first removes soft-float for libm only and
enables native FPU register constraints. The second permits original M68040
instructions that require an FPU emulation runtime. It cannot be enabled
without the first option. The archive continues to compile the original
translation units with their original definitions; neither option removes
functions or substitutes compiler/runtime builtins.

For independent `-O0` and `-O1` builds using the private feature-branch
compiler:

```sh
LLVM_SOURCE=/mnt/build/llvm/metachicken-source
OVERLAY="$LLVM_SOURCE/llvm/utils/nextstep/original"
SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc
SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31
TOOLCHAIN=/mnt/build/llvm/metachicken-llvm
CLANG=/mnt/build/llvm/builds/ia16-builtins/bin/clang
for level in 0 1; do
  BUILD="/mnt/build/llvm/nextstep-bringup/libm-83/o$level"
  cmake -G Ninja -S "$OVERLAY" -B "$BUILD" \
    -DCMAKE_TOOLCHAIN_FILE="$OVERLAY/NeXTSTEPToolchain.cmake" \
    -DNEXT_SOURCE_ROOT="$SOURCE_ROOT" -DNEXT_SYSROOT="$SYSROOT" \
    -DNEXT_TOOLCHAIN="$TOOLCHAIN" -DNEXT_CLANG="$CLANG" \
    -DNEXT_OPTIMIZATION_LEVEL="$level" \
    -DNEXT_LEGACY_DIAGNOSTICS=ON \
    -DNEXT_LIBM_NATIVE_FPU=ON -DNEXT_LIBM_FPU_EMULATION=ON
  ninja -C "$BUILD" nextstep-original-libm
done
```

`NEXT_CLANG` defaults to `NEXT_TOOLCHAIN/bin/clang`. An override changes only
the compiler executable: `llvm-ar`, `llvm-ranlib`, `ld64.lld`, and the
compiler-rt archive remain from `NEXT_TOOLCHAIN`. When the compiler differs,
the configuration queries the runtime toolchain Clang resource directory and
passes it explicitly to compile and link commands so a feature-branch Clang
uses the selected runtime resources.

Each `nextstep-original-libm` target builds `lib/libnext-original-m.a` and the
guest executable `bin/next_libm_smoke`. The archive smoke translation unit
calls through function pointers and does not define `INLINE_MATH`, so its calls
remain link references to the archive. The archive and a separate object
fixture use the selected native-FPU/emulation profile. The C smoke caller uses
the ordinary `next_original_policy`, including `-msoft-float`; this keeps its
status-probe setup from inserting native FPU instructions between an archived
math call and the following FPSR read. The object fixture separately defines
`INLINE_MATH` to execute the SDK's inline `fabsx` and `fintx` wrappers in that
same guest binary. This mixed profile checks native archive functions through
the normal soft-float NeXT C caller ABI while testing SDK inline instructions
from their own native-FPU translation unit. A post-link check requires defined
math symbols in the final Mach-O image and each required original archive member in
`next_libm_smoke.map`; the symbol table is saved beside the executable. The
archive's `IEEE/cabs.c` defines `hypot`; `IEEE/support.c` defines `drem`,
`scalb`, and `logb`.

The fixture checks basic and boundary results for square root, trigonometric
and inverse-trigonometric functions, exponential and logarithmic functions,
power, floor/ceiling, hyperbolic functions, `drem`, `scalb`, and hypot. The
direct `logb` wrapper executes FGETEXP: signed zero is preserved, while
infinity returns NaN and raises accrued OPERR without changing `errno`. It also
checks signed zero, infinity, NaN, the source's `EDOM`/`ERANGE` behavior, and
current and accrued OVFL after exp/cosh/sinh overflow, plus accrued IOP after
sqrt of a negative value and logb of infinity. The archived `IEEE/fmod.c`
has a historical sign-adjustment bug: it returns `+2.5` for
`fmod(-5.5, 2.0)`; the fixture records that original-source result as a known
limitation, not as compliant `fmod` behavior. The source maps overflow to
`ERANGE` but does not map underflow, so finite `exp(-1000)` is checked as
positive zero with `errno` unchanged. `asin`/`acos` NaN results are checked
for `EDOM`. The archived `floor.c` comment says C `rint` follows the prevailing
rounding mode, but its add/subtract implementation currently lowers through
software arithmetic helpers that use round-to-nearest-even. The archive
fixture therefore checks only that default mode, including its positive-zero
result for `rint(-0)`. The separate SDK inline `fintx` wrapper preserves
negative zero and follows FPCR. Its fixture saves and restores the full FPCR,
tests `fabs(-1.5)`, and tests `rint(±2.5)` under nearest-even, toward-zero,
downward, and upward rounding modes, including negative zero under
nearest-even.

On 2026-10-02, both the `-O0` and `-O1` mixed-profile binaries passed in the
NeXTSTEP 3.1 guest, each reporting `LLVM-NEXTSTEP-LIBM-SMOKE-PASS checks=87`
and exiting with status 0. The build compiles all 30 original source units;
each final image defines the 26 required global math functions, and its link
map records 18 pulled members from `libnext-original-m.a`.

NeXTSTEP 3.1 guest execution under QEMU's M68040 model exercises QEMU's direct
helpers for several M68040-unimplemented FPU instructions. It does not exercise
the real 68040 F-line exception and FPSP trap-handler path. A real machine needs
the appropriate FPSP/emulation runtime for those instructions. Guest success
must not be described as native 68040 hardware execution.

The SDK adapter lives only under each build directory. It copies the original
`usr/include/ansi/math.h` and `usr/include/ansi/m68k/math.h`, then removes only
top-level `__const__` tokens immediately after `double` function return types
(36 declarations and 17 inline definitions in this SDK). Original NeXT cc
treated this token as a declaration attribute; current compilers interpret it
as a qualified scalar return type, which conflicts with archived definitions.
The helper fingerprints both original inputs and adapted outputs, and rejects
unexpected adjustment counts. It leaves parameter and pointee qualifiers,
function bodies, inline assembly, macros, and the archived sources untouched.

The `nextstep-original-utilities-guest-bundle` Ninja target stages the twelve
original utility executables, binary/table inputs, and `accept.sh` under
`utilities-guest` in the build directory. Transfer that directory to a disposable
NeXTSTEP guest, then run `/bin/sh accept.sh /path/to/bundle`. Acceptance requires
`LLVM-NEXTSTEP-UTILITIES-SMOKE pass=12 fail=0` and status 0. The fixture checks
original echo, wc, diff, diffh, sort, cat, head, tee, uniq, dc, compress and tbl.
The O1 profile passed all twelve checks on 2026-10-06 with the explicit
`NEXT_LEGACY_DIAGNOSTICS=ON` option; strict diagnostic failures remain recorded.
This bundle uses the SDK runtime and does not establish full static-libc acceptance.

`nextstep-original-awk` builds all eight archived CFILES and the three generated
units at the selected optimization level, retaining debug information. The
guarded adapter stages declarations and the modern Flex input/start-state
interface without changing original inputs. SDK math calls resolve through
`libsys_s`; this SDK has no separate libm import archive. Transfer `bin/awk` and
`test-awk-guest.sh` to a disposable guest and run `/bin/sh test-awk-guest.sh /path/to/awk`.
The maintained fixture passes all ten checks with status 0 at O0 and O1. The
2026-10-06 O1 baseline faulted on the anchored regex case; #108 fixed a
byte-extending-load miscompile. Recompiling all eleven units with the updated
shared compiler on 2026-10-07 passes the regex and the complete fixture. The
accepted O1 binary SHA256 is
`df5c49ae1e6c982450f5b4d1498ae13dbcb62049c444191f734d409b3abb4976`.
Both profiles compile without legacy diagnostic demotions, preserving visible
warnings. This is bounded fixture acceptance, not complete AWK behavior coverage.
