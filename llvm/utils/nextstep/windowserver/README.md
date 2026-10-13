# Original NeXT WindowServer and Display PostScript overlay

This is the initial external CMake/Ninja project for LLVM issue #98. It reads
the original `NeXTDPS/ps-45.8` source tree and NeXTSTEP 3.1 SDK without changing
either one. Generated staging files, archives, logs, and provenance receipts
belong in a separate build directory below `/mnt/build/llvm/`.

The pinned `make-config` selects MC68020, Mach, and the 68881 floating-point
unit. `DEVELOP` preserves `-g -m68881` and builds at `-O0`; `EXPORT` maps the
archived `-O -g -m68881` profile to Clang `-O1`. Both keep `-m68881`, which
Clang lowers to the explicit `+isa-68881` target feature. The overlay also uses
GNU89 and common symbols to retain the old compiler's language and tentative
definition behavior.

The checked-in manifest is derived from the top-level `make-config`,
`makefile.common`, and all 18 package/product Makefiles. In `DEVELOP` it names
215 C files, 9 assembly files, and two opaque stage-specific Adobe object
inputs. It records the original package flags, all declared headers and misc
inputs, operator/name-table generator inputs and outputs, the configured
MC68020/Mach profile, and the product initialization PostScript list. The
manifest pins SHA-256 values for its inputs and the complete 7.7 MB DPS source
tree identity.

Configure and attempt every original package archive at `-O0`:

From the LLVM checkout root:

```sh
cmake -G Ninja \
  -S llvm/utils/nextstep/windowserver \
  -B /mnt/build/llvm/next98-ps-link-20261012/build \
  -DCMAKE_TOOLCHAIN_FILE="$PWD/llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake" \
  -DNEXT_BUILD_STAGE=DEVELOP \
  -DNEXT_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTDPS/ps-45.8 \
  -DNEXT_STARTUP_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/libc/next/csu \
  -DNEXT_KERNEL_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_PUBLIC_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include \
  -DNEXT_COMPILER_INCLUDE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/cc-31.1/include \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN=/mnt/build/llvm/metachicken-llvm
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  -k 0 nextstep-windowserver-archives
```

`-k 0` keeps Ninja building other files and package groups after a source
failure. The resulting `libnextstep-windowserver-*.a` files are compile
checkpoints only. The separate product link and PS.VM bundle targets described
below build the executable and stage its guest inputs; they do not claim full
server runtime acceptance.

`cmake/NeXTSTEPToolchain.cmake` selects only the external M68k target compiler,
assembler, SDK sysroot, and LLVM archive tools. It does not add the modern
NeXTSTEP soft-float policy. For assembly, staging runs a hash-guarded,
fail-closed translator over the nine manifest-pinned Motorola `.s` files,
then writes output-only `.S` files and per-file `.translation.json` reports.
It rewrites syntax needed by Clang's assembler while preserving original
inputs. The trap files require an explicit opt-in to omit their two pinned
`.stabs` records each; each report names the records and source lines and
states that no equivalent DWARF was generated. The initial static archives omit the old linker's
post-assembly `-r -x` local-symbol stripping step; they are not link acceptance.

The original `update_registered_names` script generates C and PostScript from
the package name headers. CMake invokes it as a host stage when `csh` is
available. On the initial host `csh` is absent, so the stage records that limit
and compiles against the hash-pinned generated files already present in the
source tree. The host outputs are never run as M68k target programs. The
`nextstep-windowserver-host-generators` target prints `UNSUPPORTED` when csh
is unavailable. Inspect `build/staged-source/stage-status.json` for details.

The original `product/Makefile` makes `PS.VM` by running
`DEVELOP-$(OBJTAG)/PS` with its `makevm.ps` program, memory flags, stream key,
and version. The NeXTSTEP 3.1 guest runner and focused legacy Mach
compatibility check are available. An exact-byte run of the original PS.VM
recipe generated a 154061-byte `PS.VM.partial` and exited with status 0.
The candidate also passed normal startup reload in an isolated NeXTSTEP 3.1
guest, printing `PSVM_RELOAD_OK` and returning status 0 without `-i`.
`nextstep-windowserver-psvm` remains `NOT ACCEPTED` until the full server passes
guest acceptance.

The original product link takes `pscrt0.o` from the NeXTSrc `csu` directory,
not the SDK's regular `crt0.o`. Its original `crt0.s`, `init_shlibs.c`,
`pscrt0.o`, `csu/Makefile`, and libc `IND_LIST` remain pinned provenance
inputs. The historical install recipe runs `indr -n ../../IND_LIST` on the
combined startup object. The maintained target applies that exact list's
external-name mapping to the original startup source before inserting the new
hook: `_environ`, `_NXArgc`, `_NXArgv`, and `_mach_init_routine` become their
double-underscore ABI names. The new `_compat_init` hook is inserted afterward
and stays single-underscore because its separate compatibility archive does
not pass through `indr`. A maintained Mach-O symbol-table check compares all
external startup names and binding classes against the pinned original
`pscrt0.o` plus the one new `_compat_init` import; it verifies that
`__mach_init_routine` remains the original common symbol so the SDK Mach
initializer can invoke compatibility initialization.

The maintained `nextstep-windowserver-legacy-mach-compat` target preprocesses a
hash-guarded output copy of `crt0.s`, translates its Sun assembler syntax,
compiles it with the unchanged `init_shlibs.c`, and combines both objects with
`ld64.lld -arch m68k -r -X`. The startup receipt records the pinned IND_LIST
hash, every mapped source name and occurrence count, and the exclusion of the
new hook from that source mapping. It also records translator and preprocessor
hashes and the full preprocessor command. The seven original startup STABS
records are omitted only under an explicit opt-in and are listed by source
line; no debug-fidelity claim is made. LLD warns that `-X` is obsolete; the
maintained object check confirms that the combined object retains the original
non-private local `eprol` symbol. The command matches the historical recipe
without claiming the old linker's full local-symbol stripping behavior.

The same target compiles unchanged libc-34.1 `mach/compat.c` with one private
state definition for `PORT_ENABLED`, initialized to `PORT_NULL`, in a separate
compatibility archive. Startup calls the original `compat_init()` immediately
after a non-null Mach initialization callback and before cthread initialization
or `main`; if the callback is null, both calls are skipped as in the original
startup control flow. The original compatibility functions retain their
`PORT_NULL` success behavior and translate `KERN_NOT_IN_SET` to success. No
Mach initializer/data implementation or SDK port-state symbol is replaced.
The adapter is a CMake/Ninja output only; the original libc and startup trees
remain read-only.

The compile includes original NeXTMach `mk-108.1` headers for the historical
`nextdev/` and `sys/` include namespaces that the SDK no longer installs.
The build-only archival include overlay maps the old root-level `<mach.h>`
name through `adapters/mach.h` to the SDK's public `<mach/mach.h>` aggregate,
then includes the original NeXT `mach_extra.h` interface. The original
NeXTSrc `mach.h` pulls in private mk-108.1 `kern/mach_types.h` definitions,
while SDK Mach interface headers import their public counterparts; both sets
define structures such as `vm_statistics` under different guards. The adapter
keeps user-space declarations in the SDK's public interface and leaves the
original kernel include root available for legacy `nextdev/` and `sys/`
headers. The overlay also copies original `mach_extra.h` and `cthreads.h`, the
imported `rld.h`, and maps `<sys/loader.h>` to the unchanged SDK
`mach-o/loader.h`. Provenance records the adapter and SDK aggregate-header
hashes, the original compatibility headers, and the full NeXTMach header tree;
the kernel headers are watched for CMake regeneration. No replacement kernel
structures are fabricated.

Output-only adapters in `adapters/source-patches.json` require exact pinned
input hashes and unique replacement matches. They preserve the 32-bit
`StmRec.data` representation in `stream/unixfopen.c` and `product/ipcstream.c`,
remove contradictory private declarations for `AllocScreenPrivate`, `EventFlush`,
`ClearWdNRect`, and `TermNRects`, and retain the `readonly` qualifier on
`ipcStmProcs` across its header and local declaration. The NeXT Mach port
assignment is split into two statements that preserve both stored values while
removing a cast-lvalue. The bintree repairs align local prototypes with static
definitions, match the declared `const` operator-vector argument, and preserve
the externally referenced `WLAt` and `WLOffsetOf` symbols. The product context
adapter makes `PSNewContextStms` return false when its
`StmCreate` allocation fails, matching the existing `PSFork` caller's
`LimitCheck` path; it increments the shared IPC stream reference only after
successful input-stream creation. The original source remains unchanged, and
the adapter is pinned to its exact source hash. The font builder
stores its pointer state explicitly in the existing 32-bit `string` fields,
and the graphics adapters split an extension-pointer cast-lvalue, convert
fixed-point coordinates before sending them to the floating-point trace helper,
export the trapezoid helper required by `product/start.order`, and remove a
redundant block-scope declaration. The M68k inline-assembly paths in
`mp/mpconv12.c` and `bitmap/bm34comp.c` retain their original GNU compiler
branches and select equivalent C operations under Clang; the rotate handles a
zero count without shifting by the word width, and the bitmap store retains
its 32-bit write and two-`pixel_t` pointer advance. Staging records each
adapter's input and output hashes; maintained tests check hash mismatch,
replacement count, header staging, unlisted-file passthrough, and the pinned
compatibility outputs.

For temporary startup tracing, configure with
`-DNEXT_STARTUP_DIAGNOSTICS=ON`. This composes the normal adapter map with a
separate hash-guarded diagnostic specification and writes the selected map to
`build/generated/startup-diagnostic-source-patches.json`. The markers use
literal `write(1, ..., sizeof(literal) - 1)` calls at WindowServer startup and
PostScript scheduler boundaries, avoiding stdio buffering. The opt-in map also
marks `PSFork` entry, successful stream creation, child-context creation,
operand-stack, dictionary-stack, and graphics-state copies, handler entry,
normal restore, parent restore, mark clearing, child-ID push, and the
normal-path `PSMakeRunnable` call. Thirteen `GSCOPY_*` markers additionally
bracket `GStackCopy` entry, each child-stack restore, completion of the drain,
state allocation and structure copying, reference updates, parent-chain
advancement, and final assignment/return. Marker writes can themselves affect
timing or wait for output; a missing next marker does not prove which operation
failed. `HANDLER_ENTER` is reached only on the
exception path. The runnable marker follows `PSMakeRunnable`; it does not show
that the child was scheduled or executed. These markers locate boundaries
reached in that run without establishing a cause or full-server acceptance.
If child startup returns an interpreter abort, one additional raw write emits
`STARTUP_DIAG: CHILD_ABORT=0x????????`, rendering the low 32 bits of `GetAbort()`
as eight uppercase hexadecimal digits immediately before the unchanged
`PS_TERMINATE` assertion. A separate fd-2 report uses static literal fragments
and a static digit table to emit `CHILD_ABORT_STATUS ABORT=0x????????
WRITE=0x???????? ERRNO=0x????????`. The fd-1 write result and errno are captured
before any reporting calls, so failed or partial writes can be distinguished
without relying on the same stack buffer. These values aid classification
when output succeeds; they do not identify the abort's cause. The original
assertion and cleanup remain unchanged. The exact formatter block was separately
compiled as C89 and executed against six golden outputs, including negative
values and signed 32-bit boundaries, through a Ninja target. The maintained
staged-C host harness also checks full, partial, `EFAULT`, and `EBADF` outcomes
and proves that later reporting calls cannot overwrite the captured errno.
The context lifecycle trace also reports the current kernel context ID at
`PSCoProc` entry and `DoQuit`, the boolean `psExecute` result before its branch,
and brackets `StmCtxDestroy` when a detached context returns false. These
records go to fd 2 using static hexadecimal formatting. `PSCoProc` handles
every context, so the historical `CHILD_ABORT` label identifies the context
that entered that branch; it does not by itself prove that the forked child
aborted. Correlate the context IDs and phase order before interpreting a run.
The option is OFF by default; the checked-in normal adapter map and original
source files remain unchanged. Provenance hashes whichever adapter map the
build selects, so an opt-in diagnostic build has a distinct fingerprint. The
`nextstep-windowserver-manifest-tests` target checks disabled byte identity,
diagnostic source hashes and replacement matches, deterministic composition,
and selected-map provenance.

For a separate event-driver probe, configure with
`-DNEXT_EVENT_ABI_DIAGNOSTICS=ON`; it can be combined with
`-DNEXT_STARTUP_DIAGNOSTICS=ON`. The probe marks entry to `PSInitEvents` and
records `open`, `mmap`, and `EVIOSEP` results, the requested `valloc` address
interval, and the first two raw big-endian 32-bit words from the mapped header.
It exits before assigning or dereferencing the original shared-memory aliases.
The interval is the requested address plus length, not proof of the kernel's
actual mapping. The pinned mk-108.1 source models `mmap` as a 0/-1 status call;
because the guest kernel is mk-149.22, a positive result is reported as an
unconfirmed convention and exits with status 148 before reading the header.
Status 147 means only that this bounded diagnostic reached successful
`EVIOSEP`; it is not event-server or guest acceptance. Original negative
`open`, `mmap`, and `EVIOSEP` paths still call their existing `perror` and
`exit` after restoring the captured errno. The probe option is OFF by default.

Use a fresh private guest and normal `./PS` startup without `-i` or `-e`
for this probe. Capture stdout and stderr to a guest file and persist the
actual shell exit status separately. Console output alone is insufficient:
the available mk-108.1 event-driver source clears `KMF_SEE_MSGS` on open and
does not restore it on close. This older source does not establish the newer
guest kernel's behavior. In single-user tests, explicitly sync the transferred
bundle and copied VM before invocation, and start the original `/usr/etc/update`
filesystem daemon so log writes can become available to read-only disk
inspection while PS runs. After PS exits, persist its status and sync again.
A non-atomic observation of a live disk may omit dirty metadata; missing files
in that observation do not prove that the guest failed to create them.

For a narrower exploratory screen-negotiation trace, configure with
-DNEXT_SCREEN_NEGOTIATION_DIAGNOSTICS=ON. It composes with startup tracing,
but not the earlier event-ABI probe because both replace routines.c. The
build first compiles the pinned SDK event-ABI assertion target; the output-only
adapter also checks the locally copied 24-byte request layout and ioctl value.
It walks only the active deviceList, with 32 as a diagnostic safety cap rather
than an SDK or driver limit, then logs each EVIOSSCR request, the returned
total, page size, rounded map length, and requested address interval. The
request sets private bytes to zero strictly as an experiment; the archived
sources do not provide the per-device private-size field used by the shipped
server. A zero setting is not a compatibility fix or an acceptance claim.

Only a zero mmap status with enough mapped bytes permits reading the two raw
offset words. The probe then attempts EVIOSEP and exits with status 149 before
assigning the original event-memory aliases or registering screens. Input
bounds, unsupported return conventions, and malformed sizes use status 150;
negative open, screen ioctl, map, and port ioctl errors retain their captured
errno and original-style perror/exit path. This diagnostic isolates the
negotiation boundary and does not continue into the WindowServer runtime.

The MAC75 normal-startup trial built from `00277de4b893` established the first
event failure. The isolated 253-action Ninja build and staged-C diagnostic
fixtures passed. Driver initialization and package registration returned;
the forked event context reached `PSInitEvents` and opened `/dev/ev0` as fd 7.
Its request to map 8192 bytes at `0x0024C000` returned -1 with errno 22
(`EINVAL`). The original `evmmap failure` error path exited, and the wrapper
persisted actual status `255`. The nonzero errno recorded after successful
open/allocation is stale state, not an additional failure. That trial reached
neither raw offset words nor `EVIOSEP`, and did not qualify mapping or port
binding. Cursor/display registration and desktop acceptance remain open.

Root resolved and independently extracted the log and status by pathname
and inode from a read-only QMP NBD observation of the active MAC75 disk.
That observation exposed the staged tree which earlier direct live QCOW2
reads missed; it remains a non-atomic observation, not a frozen guest snapshot.
The log is 2622 bytes, SHA-256
`ac6e86f0bbc588e65c341e7370813bee73ce4e7060b672d027ea993540fa86a4`;
the four-byte status file contains `255\n`, SHA-256
`ce8bafb38615aeb5d44ebbabe78ec14ac35a5de87bdc5ad5ea82a72656024ce4`.
Evidence is `/mnt/build/llvm/next75-event-result-readonly-20261013/`, including
`root-result-verification.json` (SHA-256
`396cec04b44d1eed2cbda1566529474b562ee154946d4ee5b63f67fb630d2f2e`).
No input, signal, reset or timeout followed the single wrapper invocation.

The MAC76 screen-negotiation probe built from `060b06a0b260` passed all 254
Ninja actions and independent review. Actual configure/stage checks verified
the screen-only profile, byte-identical default routines.c, the SDK gate,
and rejection of conflicting diagnostic profiles. Normal `./PS` startup
negotiated one 1120-by-832 screen with zero requested private bytes.
`EVIOSSCR` returned 0 and a total of 3282 bytes. With the actual 8192-byte
page size, mapping 8192 bytes at `0x0024E000` returned 0. The two raw header
words were 8 and 3282, consistent with the SDK's 8-byte offsets header and
3274-byte globals structure. `EVIOSEP` returned 0, and the persisted status
was the expected diagnostic `149`, before aliases or screen registration.
This qualifies negotiation, mapping and port binding for this probe only.

Root independently extracted the actual log (inode 56656, 3553 bytes) and
status (inode 56657, four bytes `149\n`) from the read-only active-disk NBD
capture. Pre/post checks verified the executable, wrapper and archive pins
and identical 154061-byte VM copies. The verification receipt is
`/mnt/build/llvm/next147-screen-negotiation-audit-20261013/post-validation/root-verification.json`
(SHA-256 `e5325b84ef0106fa30f3a186c19b1aa7665e893de0ff148d94fb736207ee5589`).
The observations remain non-atomic; no guest input, signal, reset or timeout
followed the single invocation. Production private-memory sizing, merged
globals aliases, the newer screen-registration ioctl and cursor/event/display
acceptance remain open in #147/#98. The default profile still uses the
archival event implementation.

The opt-in diagnostic built from `867a73e4f51a` passed the maintained
manifest and bundle checks. The default image remained byte-identical
(SHA-256 `9eb6153f9ea63c11dee81a4d057b4ddceca0fc5485325d8619715f3ac40c1406`).
In a fresh NeXTSTEP 3.1 clone, diagnostic PS
`6cbc09fe720f055adfa5aca7922fcb247c597cb53d2bdc42656c49257df6ae11`
generated its 154061-byte VM with status 0. Normal reload returned from
driver loading, both package registrations, and context creation, then
entered the PostScript executor. It printed `ENTRY`, all three setup
markers, and `BEF_EVENTS` immediately before `eventscontext yield`; no
`AFT_EVENTS` or process-status marker followed. This narrows this diagnostic
run to the fork/yield region, without establishing event initialization,
the cause of previous trials, or default/full-server acceptance. The process
remains running without a signal or reset. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-c-startup-diagnostic-20261012/startup-diagnostic-receipt.json`
(SHA-256 `67336b8c033543e2ec4d3d0d611fe595df891d1a6fc77ddeffecde8822dd266b`).

A second fresh clone tested the same diagnostic PS with one expression change:
`eventscontext (FORK_RETURN\n) print flush yield`. The transferred wrapper
passed host and guest shell syntax checks and matched its recorded byte count
and checksum. VM generation and copying returned status 0. This 251-byte
expression reached `VM_SETUP_OK`, but neither `BEF_EVENTS` nor `FORK_RETURN`
appeared in two unchanged no-input captures. It therefore does not separate
fork creation from yielding and does not reproduce the first run's last
boundary. The guest remains running and untouched. Interpreter execution
before the event expression needs qualification before choosing deeper fork
or scheduler instrumentation. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-fork-yield-split-20261012/fork-yield-split-receipt.json`
(SHA-256 `597fc43df2c4a323899edd8ddae993e95c1053cd1214ed72376ca1f57623a0de`).

Same-prefix controls subsequently completed in another clone. The short
176-byte expression prints `BEF_EVENTS` and quits without `eventscontext`;
two variants add only trailing spaces to reach 223 and 251 bytes. A reviewed
wrapper resets the generated VM before each case and runs the next case only
after status 0. The final screenshot directly shows status 0 for the 223- and
251-byte cases and the returned shell prompt. The short-case status is inferred
from those gates because its line scrolled off. Command length alone therefore
does not reproduce the earlier stall. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-interpreter-controls-20261013/controls-result-receipt.json`
(SHA-256 `88d26aa8358b720d2187c458ba0765999f48be36a26b590e6e18254f09c87c3e`).

The four opt-in fork markers in `873b1ef030bc` passed independent review and
both ON/OFF maintained Ninja validation targets. The OFF image retains the
`9eb6153f...` hash above. The new diagnostic image is
`c13a602f09e5cc19f6a4df65a6704e4d105cf301c8254b2525911585a1c9522a`;
its one split fork probe generated and copied a new VM with status 0 in a
separate scratch directory of the successful control guest. Both unchanged
no-input captures show `BEF_EVENTS`, `FORK_ENTER`, `FORK_STREAMS_OK`, and
`FORK_CONTEXT_CREATED`; no `FORK_RUNNABLE`, `FORK_RETURN`, `AFT_EVENTS`, or
process-status marker followed. This run passed the fork local-initialization
and stream-success gates and returned from `CreateContext`, but did not reach
the observed final runnable-child gate. The remaining interval includes state
copies, the exception handler, parent restoration, and final stack updates;
the source/emitted-code audit has not confirmed a defect there. The process
remains running untouched. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-interpreter-controls-20261013/fork-c13a602f-result-receipt.json`
(SHA-256 `81020782fb88a15eb4f6f528741561c0ded35ada6f585530b31e7cafcc0ec23c`).
These controls and marker builds do not establish full WindowServer runtime
acceptance.

The additional copy/handler/restore gates in `aa37d6f26f34` passed independent
review and both ON/OFF maintained Ninja validation targets. The OFF image
still has the unchanged `9eb6153f...` hash above; the diagnostic image is
`9dfa9ad60724db56cf432cf326a673977ef3bd83f9423d9fd1f2e63cab0b9b83`.
A fresh clone generated a 154061-byte VM with status 0 and copied it with
status 0. Both original guest checksum invocations returned `07577 151` and
the shell prompt. An initial operator receipt incorrectly described the second
checksum as pending; independent full-screenshot review corrected that report
additively, preserving the earlier receipts. Supervisor-mode idle PC samples
were not evidence of a checksum stall.

One subsequent invocation of the same 315-byte split wrapper reached startup,
driver-loading, package-registration and interpreter-entry gates, followed by
`ENTRY` and `DICT_OK`. Two unchanged no-input captures show no `FORMAT_OK`,
`VM_SETUP_OK`, `BEF_EVENTS`, fork/copy markers, or process-status marker. The
NextDimension-related undefined-symbol diagnostics precede successful return
from driver loading; they do not establish the later stopping cause. This run
has not reached the added fork gates and does not reproduce the previous
post-`CreateContext` boundary. The varying boundaries need qualification
before attributing a defect to state copying, the event ABI, or the compiler.
The guest remains running untouched; full-server acceptance is still open.
Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-fork-copy-diagnostics-20261013/fork-copy-probe-incomplete-receipt-v4.json`
(SHA-256 `3e31ef2ecfd25646c89aa915e67b875cf993725bb6b45f0312a19b3e7b4515ab`).

A read-only UFS audit located the installed original
`/usr/lib/NextStep/WindowServer` (1189064 bytes, SHA-256
`ba2b0c7651f8428a9110daf584e5bb05e4b2e6417dc2d2487742d664f5f74ec2`)
and `/usr/lib/NextStep/PS.VM.be` (249894 bytes, SHA-256
`cc6292e0da8fa48f6499f13c20e955235b077bba73ce8dffb20292f478341a4b`).
Both identify as ps-102, rather than the ps-45.8 sources rebuilt here. A fresh
guest verified their installed sizes and checksums. The executable contains
the expected VM search path and its VM contains the setup operator names.
The first static audit incorrectly missed its `-e` call and held the prepared
control. A subsequent raw-byte audit confirms that its main pushes character
`e` at `0x69d2a`, calls `GetCArg` at `0x69d2e`, and passes the returned string
to `CreatePSContext`; the default server command is selected only for a null
result. LLVM's disassembler rejected the absolute-short `PEA` instruction and
lost alignment, hiding the following call. The independent ISA-only
reproducer was fixed in #149 (integration commit `3c7dd0692e11`). Explicit
absolute-word PEA now assembles and decodes without consuming the following
instruction; unqualified absolute PEA retains its absolute-long encoding.
All 339 M68k MC, disassembler, and CodeGen tests passed both in the isolated
validation build and after incrementally rebuilding the shared toolchain.
The shared compiler includes this fix. These MC checks do not establish PS
runtime acceptance. Validation logs are in
`/mnt/build/llvm/next98-pea-absolute16-20261013/`.
The subsequent ADD.L absolute-long-to-Dn and static displaced BFEXTU gaps
were fixed independently in #150 (`0a29e0413426`, `b5fefa125913`). The latter
supports M68020 and later, signed d16(An) displacement, offset 0..31, and
width 1..32; it preserves the existing dynamic selector form. Exact-byte,
range, CPU-feature, truncation, and printer-to-parser checks pass. All 347
M68k MC, disassembler, and CodeGen tests passed in both isolated and shared
builds after these fixes; the shared toolchain includes them. Logs:
`/mnt/build/llvm/next150-mc-validation-20261013/`.
The corrected interface audit is recorded in
`/mnt/build/llvm/next98-shipped-control-20261013/startup-interface-audit.md`.
The vendor prefix control can therefore use `-e`, but its different ps-102
version still limits comparison with rebuilt ps-45.8. Original extraction
provenance is recorded in
`/mnt/build/llvm/next98-shipped-control-20261013/original-windowserver-location-receipt.json`.

The exact 176-byte setup prefix subsequently ran once on the shipped server
with its unchanged installed VM. It printed `ENTRY`, `DICT_OK`, `FORMAT_OK`,
`VM_SETUP_OK`, and `BEF_EVENTS`, followed by `Fatal system error at 0x4da16`,
an abort report, and `SHIPPED_WINDOWSERVER_CONTROL_STATUS:134`; the shell
returned. The fatal address is the return site of a `CantHappen` call in a
path that checks `psExecute` and `GetAbort`. This confirms the observed prefix
boundaries in ps-102, but does not accept clean termination or establish which
subsequent operation caused the abort. It neither accepts rebuilt ps-45.8 nor
identifies its varying stopping cause. No vendor patch or retry was made.
Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-shipped-control-20261013/vendor-control-result-receipt-20261013.json`
(SHA-256 `04b197d71abec3d390f1a29f0023d86bf4849bc4da7e499f4404b643f9e26f78`).

A fresh private guest ran the exact fork/yield expression once through a
background wrapper using the archived diagnostic PS image
`9dfa9ad60724db56cf432cf326a673977ef3bd83f9423d9fd1f2e63cab0b9b83`.
VM generation and copying returned zero; both VM files were 154061 bytes with
BSD checksum `54408 151`. The wrapper reported actual PS child PID 60
(background helper PID 59). This run reached `DICTSTACK_COPIED`, immediately
before `GStackCopy`, but no `GRAPHICS_COPIED`, child completion, or post-launch
shell prompt was observed. A submitted `ps -l 60` produced no visible result;
it is not treated as executed, and `ps -m` was not submitted.
Twelve read-only CPU snapshots show kernel clock/timer, network timeout, and
idle-thread contexts, not a saved PS task PC or a demonstrated wait channel.
The background launch also changes shell stdin semantics, so it is a
diagnostic boundary rather than an identical foreground control. The guest
remains running without signals, resets, or a retry. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-background-ps-20261013/operator-artifacts/background-ps-observation-20261013-v3.json`
(SHA-256 `edf06f6b01f8f65cc27938038c84f5009ee680dbdcf40380a354e86253f831cd`).
The additive `background-ps-observation-20261013-v4-hash-correction.json`
restores the complete preboot disk hash; the subsequent
`background-ps-observation-20261013-v5-path-correction.json` supplies the correct
clone path from `clone.json` and the QEMU drive argv, correcting a stale path
in launch metadata. The latter has SHA-256
`4e80d5ea130a6ab02ac62db626fbd583445c053139bb7df2380e561942db68c3`.
Neither correction changes the observation or hashes the modified live clone.
A read-only source/object audit confirms the marker ordering and finds no
explicit wait in `GStackCopy`; its drain, allocation, reference-copy, and
traversal substeps remain unqualified. Audit:
`/mnt/build/llvm/next98-wait-audit-20261013/fork-graphics-audit.md`.

A fresh guest using the separately built graphics-copy diagnostic PS image
`365c01e748f1606dd23a13e73c6a35b5e1bdc1d24282ef96daa0024aed1e5a3c`
completed VM generation and copying with status zero. Both VM files were
154061 bytes with BSD checksum `26674 151`. The console showed all 13 distinct
`GStackCopy` markers, two child-stack restores, two parent-state copies, and
the subsequent fork markers through `FORK_RUNNABLE`. Three retained no-input
captures have identical pixels. No caller `FORK_RETURN`, `AFT_EVENTS`, child
status, or returned prompt is visible; the retained frames also do not establish
the child PID. This is progress in diagnostic coverage, not clean runtime
acceptance or evidence that instrumentation repaired a failure.
Frozen observation:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-gstack-diagnostics-20261013/operator-artifacts/gstack-copy-diagnostic-observation-v2.json`
(SHA-256 `6148994bcb3ff0e5e4a1b94e62e9ac0299c8f02c7aa7685e6d14caf30c1b2e5a`).
Its additive disk-hash correction is
`gstack-copy-diagnostic-observation-v3-hash-correction.json` in the same directory
(SHA-256 `89e69c82bdb9f9ef9bb288b08e8cd53f8836b5b4ed337d9c4c47343f48ab2a6b`).
The correction restores the missing final hexadecimal digit in the base and
preboot clone hashes; it does not claim a hash for the subsequently modified
live clone or change the runtime observation.

The old and new graphics-copy object audit found matching frame layouts and
core memory operations, with additional diagnostic writes in the new image;
it found no concrete compiler defect in the inspected path. A separate source
audit shows that `FORK_RUNNABLE` precedes the C return, caller-side `dup detach`,
and any demonstrated event-child execution. It does not establish that
`initevents` or event-device setup ran. Audits:
`/mnt/build/llvm/next98-wait-audit-20261013/gstack-old-new-codegen-audit.md` and
`eventscontext-after-fork-audit.md` in the same directory. The next control
uses an empty forked procedure, then detach and yield, to test these boundaries
without event-device initialization.

The interpreter also checks its time-slice condition between operator calls
and may yield before the next caller marker. Thus a missing caller marker does
not establish that the child remained unscheduled. The source-backed
`psfork-timeslice-addendum.md` in the audit directory corrects the stronger
wording in the earlier `psfork-return-boundary-audit.md`; neither audit
establishes that this condition fired in the guest.

The subsequent empty-child control ran once on a fresh guest with the same
diagnostic PS image. Generation and copying returned zero; both VM files were
154061 bytes with BSD checksum `51544 151`. Its exact 269-byte expression used
`mark {} fork`, a `RAW_FORK_RETURN` marker, `dup detach`, a `DETACH_RETURN`
marker, and `yield`. Both return markers were observed, followed by child
`PS_COPROC_PS_EXECUTE`, `Fatal system error at 0x400cc`, and the wrapper's
actual child status 134. No `AFTER_YIELD`, PID, or returned prompt is visible.
The fatal address maps to the return site of `CantHappen` in
`Assert(GetAbort() == PS_TERMINATE)` after the child's `psExecute` returns
nonzero, before stream cleanup. The trace therefore demonstrates fork return,
detach return, and child entry, but not clean child completion; it does not
identify the exact abort code or cause beyond excluding `PS_TERMINATE` (-10).
No event-device operation appears in this
control expression. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-pure-fork-control-20261013/pure-fork-control-result-receipt.json`
(SHA-256 `c4a1982e7c09bb655513a917301af609157821cb175544cd20409b10c0c23309`).

A separate source audit also finds that finishing a forked child force-closes
its output stream. Only the production IPC stream has the shared reference
count; this CLI context shares a Unix stream. Consequently post-yield parent
output is not a reliable clean-completion expectation for this probe. That
limitation does not explain the observed assertion before cleanup. The next
diagnostic must classify the child's interpreter abort while preserving its
original handling. The stream audit is
`/mnt/build/llvm/next98-wait-audit-20261013/parent-output-after-fork-audit.md`;
the child-close path is `StmCtxDestroy` -> `CloseFile(..., true)` -> `UFClose`.

The abort-diagnostic image
`5c51f58200558e6a5ceffff71f6ae11b8b4390457b6558dbea69138c118a78dc`
was then tested once on another fresh guest with the same empty-child control.
Generation and copying returned zero; both VM files were 154061 bytes with
BSD checksum `13115 151`. Fork and detach returned, the child entered
`PS_COPROC_PS_EXECUTE`, and the wrapper reported status 134 after
`Fatal system error at 0x4022c`. That address is the corresponding assertion's
`CantHappen` return site in this image. No `CHILD_ABORT=...` line is visible,
so the numeric abort code remains unknown. The compiled formatter passed six
host golden-output checks, but that does not validate its target runtime
imports or the guest write of its stack buffer. Investigation of that missing
output remains open; neither this diagnostic nor full WindowServer execution
is accepted. Frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-child-abort-control-20261013/child-abort-result-20261013T033059Z.json`
(SHA-256 `21f2b628653d56b747594e136037b817f1de2e3838904d435b2962b37db5f34d`).
The guest was left untouched after the captured invocation.

A standalone M68020/68881, `-O0` target probe subsequently ran the same
formatter block against the original NeXTSTEP 3.1 SDK runtime on a fresh guest.
It checked the buffer against six exact golden outputs before each real SDK
write. All six lines appeared, every write returned 37, and the wrapper
reported `FORMATTER_PROBE_PASS=1`, status zero, and a returned shell prompt.
This qualifies the formatter and its `memcpy`/`write` imports on the normal
process stack; the failing interpreter child's context and write remain
unqualified. The frozen receipt is
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-child-abort-formatter-20261013/formatter-target-result.json`
(SHA-256 `a589da2a8038eb7fb769c1c1561c590fb032a77743bd14871dfe277a3a683aa0`).
The receipt also records a corrected host-only staging mistake from an
inherited guest-helper path. No transfer or execution occurred in the old
guest; subsequent helpers derive the run from their own directory and verify
QMP and TFTP routing before input. No further guest input followed the probe.

Inspection of the original runtime also exposed missing dedicated long-form
`ANDI`, `ADDI`, and `SUBI` data-register decoding, tracked and fixed in #151.
The MC-only records preserve generic arithmetic instruction selection.
All 348 M68k MC, disassembler, and CodeGen tests pass in both the isolated and
shared compiler builds; the original runtime's full `memcpy` function now
disassembles without warnings. This improves inspection coverage while the
child interpreter failure remains open.

The independent fd-2 diagnostic then ran once in the fresh MAC70 guest with
PS image `d652ae32594f2994e9aeb48de79a849c39e5a49d5194094c87fa4392d71f845d`.
VM generation and copying both returned zero; both files were 154061 bytes
with BSD checksum `2612 151`. The empty-child control reached fork and detach
return, then reported `CHILD_ABORT_STATUS ABORT=0xFFFFFFFC WRITE=0xFFFFFFFF
ERRNO=0x00000009`. These are `PS_STOP` (-4), a failed fd-1 write (-1), and
`EBADF` (9), respectively. Thus the missing stdout diagnostic was caused by
an invalid descriptor rather than a successful invisible write. The original
abort assertion still failed at its mapped return address `0x403f6`; the
wrapper reported status 134 and returned to the shell. `AFTER_YIELD` was absent.
Despite its `CHILD_ABORT_STATUS` label, this diagnostic runs in the generic
`PSCoProc` used by both the initial `-e` context and fork children. It does not
identify which context returned the stop. The source permits a normal empty
child to finish and close the shared Unix stdout, followed by the parent's
`AFTER_YIELD` flush raising `ioerror` and then an unhandled `stop`. The next
diagnostic must distinguish that sequence from a child failure by recording
context identity, execution result, and teardown boundaries. The runtime
sequence remains unproven; this is not WindowServer acceptance or an event-ABI
test.

Root independently inspected the full-resolution capture and verified all
16 immutable artifact hashes in the frozen receipt:
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-child-abort-write-20261013/child-abort-write-result.json`
(SHA-256 `b8bf9ed49ee0ec022c46ed9644eaf02921e6ec411da2aca72810632faa4872cc`).
The initial direct script invocation could not execute the non-executable
TFTP download and started no PS process. The unchanged wrapper subsequently
ran once through `sh`; no guest input followed that run. The guest remains
preserved alongside the previous trials.

The context-specific diagnostic subsequently established that sequence in
the fresh MAC71 guest. Context `0x00C00003` entered after fork/detach, returned
from `psExecute` with result zero, completed both detached-stream teardown
markers, and entered `DoQuit`. Context `0x00800003` then returned with result
one and reported `PS_STOP`, failed fd-1 write, and `EBADF`; its unchanged
assertion failed at the mapped address `0x40450`, with wrapper status 134.
Thus the empty fork child completed normally. The initial context failed
after the child's teardown; `AFTER_YIELD` remained absent. The source audit
identifies shared Unix stream ownership as the repair tracked in #152:
`PSNewContextStms` shares the output stream but increments a reference only
for IPC streams, while detached Unix-child teardown closes the descriptor
and destroys the shared stream. Parent output can then use invalid state.

VM generation and copying both returned zero; both VM files were 154061 bytes
with BSD checksum `07963 151`. Root independently inspected the full-resolution
capture and verified all 54 immutable artifact references in
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-context-timeline-20261013/context-timeline-result.json`
(SHA-256 `9fd3989069adeb775df847fef11469369285247676ce63a6f04e911aae93d965`).
No guest input followed the single wrapper invocation. The context diagnostics
passed maintained staged-C host checks and the isolated 253-action Ninja build.
Unix-fork end-to-end acceptance was still open at that diagnostic checkpoint.
The subsequent #152 repair gives each Unix child an independent output stream
and duplicated descriptor, flushing the parent before duplication. IPC streams
retain their existing shared reference and finalizer behavior. If context
construction fails before returning, the repair invalidates the child stream
bodies before disposing of their owned streams, preserving later GC safety and
the original exception. Original source and SDK files remain unchanged.

The isolated repair build completed all 253 Ninja actions, including actual
staged-C ownership, setup-failure, registered-body rollback, and original IPC
finalizer fixtures. The startup diagnostic consolidation produces exactly the
same staged diagnostics as the previous sequential replacements.

The unchanged empty-child fork wrapper then passed in fresh MAC72: context
`0x00C00003` completed normally and closed its detached streams; the initial
context printed `AFTER_YIELD`, returned with `PS_TERMINATE` (-10), and entered
`DoQuit`. Its diagnostic write returned 37 bytes with errno zero. The wrapper
returned status zero and the guest displayed its shell prompt. No guest input
followed that invocation. This accepts the Unix-fork repair; event ABI and full
WindowServer execution remain open.

The preserved MAC72 receipt is
`/mnt/build/llvm/nextstep-bringup/guest-runs/next98-unix-fork-ownership-20261013/unix-ownership-result.json`
(SHA-256 `2b61318ea2dc02e97a63f712d79fbad2d17c90a0620cc1c6628dadc614138075`).
Root verified 13 artifact hash references and the full-resolution captures;
`unix-ownership-root-verification.json` in the same directory corrects two
transcribed diagnostic labels without changing the frozen original receipt
(SHA-256 `6e005db3834b62f6631e9187c3ed2ddf5ebfbfc0417438d386f2c13a6926a7b5`).

At configure time, `generated/provenance.json` records source tree and manifest
hashes, the complete SDK tree, NeXTMach header tree, compatibility-header and
adapter hashes, the staging, assembly-translator, PS-link, and PS.VM bundle
helper hashes, compiler/linker/archive tool hashes, compiler-rt hash, and
original startup object hash. A maintained identity test changes those helper
bytes at the same temporary path and checks that the build fingerprint changes.
Ninja's CMake regeneration dependencies include the tools and pinned build
inputs; a changed tool or staging input updates the provenance define in
compile commands so target objects rebuild. Configure rejects build
directories that overlap the read-only DPS source, startup and kernel sources,
original compatibility-header trees, SDK, canonical toolchain, shared LLVM
source, or this project.

The canonical `DEVELOP` source/archive sweep compiled all 215 C translation
units, assembled all nine translated assembly units, and built all 18 package
archives (224 source translation units). The dedicated #140 compatibility
target adds the original libc port-set behavior and adapted startup object.
The original DEVELOP product now links successfully. The focused legacy Mach
compatibility guest smoke passes; generated PS.VM and full WindowServer guest
acceptance remain open.

The maintained staging and provenance test target checks the manifest, all
nine staged assembly reports, source adapters, and same-path identity changes
for staging, translation, and PS-link helper bytes:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  nextstep-windowserver-manifest-tests
```

It verifies all nine staged `.S` files against translator output, checks their
per-file source/output hash reports and the exact two-file STABS opt-in, runs
the translator's 15 tests (66 assertions), checks the #140 startup adapter and
its explicit seven-record STABS receipt, exercises the unchanged compatibility
functions against the SDK's audited 32-bit port-set ABI and return codes, and
verifies that staging, translator, PS.VM bundle, startup-adapter, and link
helper byte changes at stable paths change the build fingerprint. It also
rejects same-path stale PS.VM source, manifest, provenance, and linked-image
inputs before creating a bundle.

The archive target remains:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  -k 0 -j 8 nextstep-windowserver-archives
```

The root acceptance build independently verified all 18 original archive
hashes before normalization and normalized the six archives containing
translated assembly. This completes the package archive checkpoint, but does
not establish that the server links or runs.

The maintained startup/compatibility objects can be built independently:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  nextstep-windowserver-legacy-mach-compat
```

The maintained manifest-test target also checks the rebuilt startup object for
the original local `eprol` text symbol, the combined `__init_shlibs`, and the
unresolved `_compat_init` call that the following server link must satisfy.

The maintained `nextstep-windowserver-develop-ps` Ninja target performs the
original DEVELOP link attempt after its archive and compatibility dependencies
succeed:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  nextstep-windowserver-develop-ps
```

The link helper derives the exact package order, forced symbols, and old-to-new
aliases from the pinned `product/Makefile`. It uses the adapted original PS
startup object, the legacy Mach compatibility archive, the SDK's hashed
`libsys_s.a`, and the provenance-pinned compiler-rt archive. To
preserve the original per-assembly `ld -r -x` step, it creates temporary
build-directory archive copies, strips only the translated assembly objects,
and verifies archive member order before linking; source archives and originals
remain untouched. The LLD command supplies `-static`, which its M68k NeXTSTEP
`MH_EXECUTE` backend requires explicitly. This keeps the fixed-VM library
inputs: the maintained LLD regression `lld/test/MachO/nextstep-fvmlib.s`
verifies a static executable can retain `LC_LOADFVMLIB` records. The helper
preserves the pinned recipe's `-seglinkedit -segprot __LINKEDIT rwx r` flags
and the historical M68k NeXTSTEP relocation forms now supported by the
maintained linker fixes.

Before any linker or archive command, the helper verifies the manifest bytes
against the provenance manifest hash, recomputes the provenance payload
fingerprint, and checks that fingerprint against the configure-time value
embedded in the Ninja command. It records the full link command, input hashes,
link map, stdout/stderr log, and status receipt under
`build/link/DEVELOP-mc68020/`.

The 2026-10-12 root acceptance build links the original DEVELOP product with
all 224 source translation units, 18 package archives, the #140 compatibility
closure, original SDK libraries, and compiler builtins. The resulting static
M68k `MH_EXECUTE` has no undefined symbols. Independent inspection confirms
its `LC_UNIXTHREAD` PC selects `start`, not `_main`, after linker fix #143.

The focused compatibility executable passed all 11 checks in a NeXTSTEP 3.1
guest using the same adapted startup and original compatibility archive. Its
SHA-256 is `962c795977d1fff90a2b2500545291edba802d1a1de33e1c66ccb835a2ae2aa5`;
it printed `LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-PASS checks=11 failures=0 exit=0`
and returned shell status 0. This accepts the #140 legacy port closure and
#143 startup selection, not the full WindowServer process. The original
PS.VM recipe has since generated its 154061-byte candidate, and normal startup
reload printed `PSVM_RELOAD_OK` with status 0 in a separately cloned guest.
The initial reload emitted `rld(): PS Unknown flags (type) of section 0
(__TEXT,__text) in load command 1`. Issues #145/#146 fixed original-RLD
section attributes and load commands; raw module loading and external
callback execution passed in the original guest. See `rld-runtime/README.md`.
The reload probe uses an explicit `-e` marker and `quit`, so it does not
accept the default WindowServer program.

The shared compiler at `metachicken` revision `6de6e5a4410d` rebuilt the full
DEVELOP PS and its staged bundle. The PS SHA-256 is
`fedbc34b6ff847984a087cf4a7145776b0cd00d0169b24f631496578f5dd39f0`.
A fresh isolated NeXTSTEP 3.1 guest generated the 154061-byte VM candidate
and reloaded it with `PSVM_RELOAD_OK`; both commands returned status 0.
The old section-attribute diagnostic disappeared. Runtime package loading
reported undefined symbols, but the reload marker followed those diagnostics.
Default server startup then reported the same imports and remained running
without an observed desktop or process status. This is inconclusive server
acceptance, not a successful desktop or a proven compiler defect. Evidence is
in `/mnt/build/llvm/nextstep-bringup/guest-runs/next98-rld-fixed-server-20261012/`,
including `canonical-ps-trial-receipt.json`. Installed module compatibility
and the later event/desktop startup sequence remain under investigation in #98.

Issue #147 tracks qualification of the event ABI: this build selects mk-108.1
headers, whose `EVIOST` request and shared-memory queue offsets differ from the
NeXTSTEP 3.1 SDK. The pinned SDK compile probe places `EvGlobals.lleq` at
offset 74, correcting the earlier 76-byte assumption. Original NeXT cc-31.1
uses 16-bit structure alignment, supporting that result. This is a static SDK
qualification, not proof of the running kernel's ioctl or mapping behavior.
The opt-in `nextstep-windowserver-sdk-event-abi` Ninja target now maintains
that check in the overlay; see [SDKEventABI.md](SDKEventABI.md). It compiles
only an assertion object, pins the SDK event header, excludes host headers,
and records compiler, source, included-header, object, and depfile hashes.
It is separate from the default/product targets and changes no event code.
Root rebuilt the target and passed the maintained manifest/staging/adapter
checks, verified 24 artifact/header hashes plus compiler identity, and
confirmed wrong-pin rejection leaves no outputs.
These differences have not been established as the startup
cause. An isolated diagnostic places its first marker after `nextdict begin`,
`0 setobjectformat`, and `0 vmreclaim`; none of its phase markers appeared.
That observation does not establish that `eventscontext` was reached. The
separate early-setup probe subsequently printed `ENTRY`, `DICT_OK`,
`FORMAT_OK`, and `VM_SETUP_OK`, then returned shell status 0. This accepts
those three setup operators independently, without event or desktop startup.
Its receipt is
`/mnt/build/llvm/next98-asm-20261012/early-setup-probe-fedbc34b/receipt.json`
(SHA-256 `e0826e32f42ef4c336c741773fcf02de30e5dfe7ad35a86cc75f273444544e1e`).
The earlier inconclusive event-stage probe remains preserved; its frozen
receipt is `/mnt/build/llvm/next98-asm-20261012/event-stage-fedbc34b/event-stage-receipt.json`.
A separate events-only invocation, with `ENTRY` and a marker immediately
before `eventscontext yield`, again displayed neither entry nor phase markers.
It remains running and is not evidence that event initialization was reached.
Its receipt is
`/mnt/build/llvm/next98-asm-20261012/eventscontext-probe-fedbc34b/receipt.json`
(SHA-256 `69e01962f85eef492817154a33656550d4b8f30b0699c66d01aef29c40b511b5`).
The installed NeXTDimension display module is the only display `reloc` found
by the read-only guest listing; its requested APIs are absent from PS 45.8.
No speculative aliases, event-header rewrites, or original OS changes were made.

The host-only `nextstep-windowserver-psvm-bundle` Ninja target stages the
linked PS image, the current manifest's PS.VM inputs in their original relative
tree, and a derived `makevm.ps` under `build/psvm-bundle/`. It creates the
`DEVELOP-mc68020` guest run directory beside the product/init/package tree and
copies `PS`, `registernames.ps`, and `exec_copyright.ps` there. The derived
template applies only the pinned Makefile substitutions for `/INIT/`,
`/SOURCES/`, `/CUSTOMDICTNAME/`, and its `VAX ONLY`/`PRODUCT ONLY` line filters.
The run directory includes `generate-vm.sh`, generated from the receipt's
validated `guest_recipe.argv` with shell-safe argument quoting. It uses the
current directory as the recorded guest working directory, refuses to overwrite
an existing `PS.VM.partial`, runs the original command, propagates the PS exit
status, and prints `LLVM-NEXT-PSVM-STATUS` markers with the shell's `echo`
builtin. A zero status is reported only as `CANDIDATE_NOT_ACCEPTED` when the
output file exists; the launcher does not perform VM reload or acceptance
checks. Run it on the guest from the bundle's `DEVELOP-mc68020` directory with
`/bin/sh ./generate-vm.sh`, rather than typing the PostScript expression
through QMP. For another attempt after an output exists, stage a fresh bundle.
For transfer to the guest's old `tar`, package the staged tree with explicit
ustar format, for example `tar --format=ustar -C build/psvm-bundle -cf bundle.tar .`.
PAX extended headers are not supported by the original guest extractor.
The bundle receipt records input and
output hashes, the launcher hash, exact DEVELOP VMFLAGS, stream key, version,
guest working directory and argv, and
`status: staged-not-generated`. The host never executes the M68k PS image and
does not create `PS.VM.partial`.

An earlier interactive guest attempt typed the PostScript `-e` expression
through QMP. The guest keyboard mapping dropped its braces, so that run did
not execute the original recipe and its `stackunderflow` result is invalid
evidence about PS.VM generation or the compiler. The exact-byte launcher run
above generated the candidate successfully and the normal reload probe passed;
full-server guest acceptance remains open.

Run that staging target after the original PS link succeeds:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  nextstep-windowserver-psvm-bundle
```

The helper rechecks the source and pinned manifest, provenance payload and
configure-time fingerprint, per-input source/staging hashes, and PS link
receipt before writing the bundle. It rejects output overlap with source,
SDK, toolchain, shared LLVM source, symlinked output paths, and destinations
outside `/mnt/build/llvm/`. This prepares a reviewable guest payload; it does
not run or transfer it and does not change the separate NOT ACCEPTED status of
`nextstep-windowserver-psvm`.

A focused mechanics probe ran `ld64.lld -arch m68k -r -x` on the translated
`coroutine/xfersun.S.obj`, rebuilt a copy of the existing coroutine archive,
and preserved its member order. The original archive SHA-256 remained
`eeabac8030d31a4e52b37ab8b734eba220ad8fcff1e9354fd9e8a36a6b118812`. This
checks only the output-only archive transformation; it is not the full PS link
attempt.

The compiler gap remains reproducible independently: without the output-only
Clang fallbacks, the shared integrated assembler rejects M68k inline operands
`rorl %d1,%d0`, `movew %d1,%d0`, and `movel %d0, %a0@+` with
`unexpected token parsing operands`. The source adapters select equivalent C
operations for those two C files while leaving their original GNU compiler
branches intact. A standalone reproducer and exact command result are in
`/mnt/build/llvm/next98-compile-20261012/rollright-inline-asm-repro.c` and
`rollright-inline-asm-repro.log`.

The translator accepts only the nine pinned assembly paths and hashes. It
rewrites syntax, not instruction semantics; unknown directives, instructions,
and ambiguous constructs stop staging with a path and line. Per-file reports
and stage status record source/output hashes, conversion counts, and the
two-file STABS opt-in. Translation success does not guarantee that the shared
assembler implements every translated instruction, and neither translated
assembly nor package archives constitute runtime acceptance.

The original `-g` and `-m68881` profile remains enabled. The new linker receipt
is separate from compile and runtime acceptance, and no change was made to the
read-only original source or SDK.

Run the manifest and staging-safety checks with:

```sh
ninja -C /mnt/build/llvm/next98-ps-link-20261012/build \
  nextstep-windowserver-manifest-tests
```

The fixtures verify that an omitted declared source, a missing source file,
an input path escaping the source root, source-overlapping and symlinked output
paths, and a changed source hash are all rejected before staging.
PS.VM inputs preserve every `INIT_FILES` entry and also record active literal
`run`/`Run` references from `product/makevm.ps`. The scanner understands
PostScript comments and parenthesized strings so percent signs inside strings
remain data; it is intentionally not a PostScript interpreter. Only simple
`/INIT/<file>`, `/SOURCES/<file>`, and local `registernames.ps` references are
accepted, and each resolved input is hash-pinned in the manifest.
`EXPORT`/`-O1` is an independent later validation profile, not a result of
this initial `-O0` checkpoint. No GNUstep substitute is used.
