# IA16 DOS runtime handoff

The maintained DOS runtime is the ChickenParts IA16 newlib port. Completed
issue #276 supports all five memory models: tiny, small, medium, compact and
large, with native, Full LTO and Thin LTO compile/link lanes.
Consumers use its target headers, startup objects, libraries and complete
compiler-rt builtins together. Preen uses this runtime rather than a private libc.
The alignment follow-up below supplies the corrected linker layout for #301.

## Current all-model handoff (#276)

The public source pins are
[LLVM `dc066c0237d4`](https://github.com/ChickenParts/llvm/commit/dc066c0237d403834601cd94f4da82d11877846a)
and [ia16-newlib `259e74f44`](https://github.com/ChickenParts/ia16-newlib/commit/259e74f44fd779df21198f8dc92fedd44cce69f1).
Use the current Newlib
[`metachicken` build instructions](https://github.com/ChickenParts/ia16-newlib/blob/metachicken/libgloss/ia16/README.clang-build.md)
for the Ruby/Ninja sysroot builder and
[SharedBuild.md](SharedBuild.md#ia-16-compiler-rt-builtins) for the maintained
five-model builtins build, installation and compiler handoff. The
[pinned Newlib instructions](https://github.com/ChickenParts/ia16-newlib/blob/259e74f44fd779df21198f8dc92fedd44cce69f1/libgloss/ia16/README.clang-build.md)
retain this release's recipe.

| Model | Code pointers | Data pointers | DOS image |
| --- | --- | --- | --- |
| tiny | near | near | COM |
| small | near | near | MZ |
| medium | far | near | MZ |
| compact | near | far | MZ |
| large | far | far | MZ |

Source the newly generated profile for the matching compiler and sysroots.
Its `ia16_link_<model>` functions invoke the normal Clang driver, which selects
the matching compiler-rt archive automatically. The profile supplies the model's
CRT, linker script, Newlib, libgloss and libm:

```sh
. /path/to/ia16-dos-install/profile.sh
ia16_clang_medium -c application.c -o application.o
ia16_link_medium -Wl,--gc-sections application.o -o APPLICATION.EXE
```

The same helpers exist for all five model names; tiny produces a COM image.
For Full LTO add `-flto` to both compile and Clang link commands; for Thin LTO
use `-flto=thin` on both. The current profile carries the 8086 and emulated-TLS
backend settings through both link routes. Its `ia16_direct_link_<model>`
functions invoke LLD directly and query Clang for the matching archive:

```sh
ia16_direct_link_medium --gc-sections application.o -o DIRECT.EXE
/path/to/installed-compiler/bin/clang --target=ia16-pc-msdos -march=8086 \
  -mmemory-model=medium --rtlib=compiler-rt -print-libgcc-file-name
```

The query uses the installed resource layout described in `SharedBuild.md`;
substitute the selected model rather than hardcoding an archive path. Omitting
`-mmemory-model` retains the small/default archive.

Qualification covers 60 logical helper/runtime scenarios through 25 distinct
executions under verified Intel 8086 emulation in 86Box, with exact image hashes,
output, arguments, environment and DOS exit receipts. Native, Full LTO and
Thin LTO use both driver and direct linking. Medium/large execute more than
64KB of live code; compact/large use more than 64KB of live static data and
simultaneous heap allocations. Separate compact/large programs also pass with
one complete 65536-byte (64KB) static object. These are verified emulation
results, not physical-hardware qualification. The pinned Newlib instructions
describe the per-segment and far-heap allocation bounds.

The records below are historical snapshots. Their immutable prefixes retain
their original model, LTO and loader limitations; #276 does not add far-model
support to those old installations. Adopt #276 through a new compiler/runtime
build and its generated profile.

## Alignment follow-up (#301)

[ia16-newlib `903835101`](https://github.com/ChickenParts/ia16-newlib/commit/903835101aa906fb474aaca7a702d836dcf0299d)
fixes the Clang MZ script's forced two-byte BSS address. LLD now chooses BSS
alignment from the selected inputs, while its load address retains the same
offset within DGROUP. This includes COMMON and explicitly near BSS in compact
and large models; far-bank placement and tiny COM output remain covered.

The replacement immutable runtime package uses compiler
[LLVM `72e2fb3a4c40`](https://github.com/ChickenParts/llvm/commit/72e2fb3a4c40cc97039aea0380c030a34399b34d).
Its `IA16-DOS-HANDOFF.json` binds the source pins, compiler package, generated
profile, installed files and guest receipts. The manifest SHA-256 is
`c606635a78603256818a7fba3726060a0fc761177e7651a679c46d295faf36d6`.
Use the new package's profile rather than editing an older installed script:

```sh
. /path/to/alignment-fixed-runtime/profile.sh
ia16_clang_medium -c application.c -o application.o
ia16_link_medium application.o -o APPLICATION.EXE
```

Fresh qualification passed 18 host tests with 1,066 assertions and all five
freshly source-built runtimes in native, Full LTO and Thin LTO lanes. Each lane
used both driver and direct links, for 30 successful DOSBox Staging 386 program
executions. Runtime checks verify 4-, 8- and 16-byte alignment, initialized and
zeroed data, neighboring bytes, and explicitly near BSS in far-data models.
The volatile address checks remain live after optimization. These results do
not extend the original #276 package's independent 8086-emulator qualification
to the new compiler/runtime pair. DOS loads MZ images at paragraph boundaries;
physical alignment above 16 bytes needs additional runtime/loader support.
No new LLVM compiler build was required for this linker-script repair.

## Historical small-model LTO handoff (#243)

The sealed, read-only replacement prefix is
`/mnt/build/llvm/issue243-runtime-script-candidate` (the staging name is retained
after qualification). Its companion is
`/mnt/build/llvm/issue243-runtime-script-candidate.json`, SHA-256
`b3bfa0cc8b2c901912519917a9eb3e7050bd48bccd2051124f4eb6418a3e83aa`.
It binds ia16-newlib source
`8b2d91364334e4180bff5a76f965d434b579540e` on
`work/issue243-mz-lto-20261024` and the existing frozen compiler/header/builtins
prefix `/mnt/build/llvm/handoffs/ia16-7c0a6c568bd6-flags-20261024`.
The previous #241 prefix remains unchanged and usable for ordinary native
builds; it does not gain this LTO-capable script.

```sh
. /mnt/build/llvm/issue243-runtime-script-candidate/profile.sh
ia16_clang_small -Oz -ffunction-sections -fdata-sections -flto \
  -c application.c -o application.o
ia16_link_small -plugin-opt=mcpu=8086 -plugin-opt=-emulated-tls \
  --gc-sections application.o -o APPLICATION.EXE
```

For ThinLTO use `-flto=thin`. The helper invokes LLD directly; pass both backend
options explicitly as shown. Native compile/link and tiny helpers remain
available; the tiny script is unchanged, and this release does not qualify
tiny LTO. Existing profile users change only the sourced prefix when adopting
the replacement, plus the explicit LTO compile/link options if desired.

This incremental release preserves all #241 CPU-helper object bytes and archive
membership/order, baseline libc/CRT/headers and compiler-rt builtins. It
regenerates the small linker script from maintained source through the Ruby
helper's `--regenerate-small-linker-script` option and Ninja `stage-candidate`
target. `seal` verifies the staged tree and external acceptance receipt.
Archive container hashes change while all 46 member contents remain identical
to #241; use the new recorded archive hashes when updating consumer locks.

| Artifact | SHA-256 |
| --- | --- |
| Small script | `f3515935e5d8eab3c0499c3784c1f6ac8eef408ad8c3099f1033250353d84b10` |
| `libdos-s.a` | `e57049a25db6cb0e9587ee177788fbfee300f92838f851bc3c1cce28b749d8ff` |
| `libdos-t.a` | `88fdad0009714da535339b66f132606f392a81813658b71c3ddc248ac576190f` |
| Candidate manifest | `ed7d38e3297b82059c59409225d0c663b3a7b03c0a4ea7529ceecaa357504918` |

Headless DOS acceptance covers 8086 near small-model native/FullLTO/ThinLTO
fixtures with TLS, constructors/destructors, file I/O, cleanup and DOS exits
0/23. Actual eight-unit Preen FullLTO/ThinLTO clears its code-segment overflow
and passes help/report/invalid-option checks with DOS exits 0/0/2. Rebuilds
using the sealed prefix's installed script reproduce those guest-tested EXEs
exactly. See [IA16LTO.md](IA16LTO.md) and the
[acceptance record](plans/2026-10-24-ia16-mz-lto-acceptance.md) for evidence and
limits, including the binary script's handling of arbitrary SEGELF companions.
This does not claim full Watcom parity, far-model runtime or graphical output.

## Historical CPU-classifier repair (#241)

The replacement runtime is
`/mnt/build/llvm/handoffs/ia16-dos-b850f444af6b-cpu241-20261024`.
Its maintained source is
[ChickenParts/ia16-newlib, b850f444af6b](https://github.com/ChickenParts/ia16-newlib/commit/b850f444af6bfa0d28cfeddef34e9fb10b475627),
pushed on `work/root-issue241-integration-20261024`. The profile binds the
qualified LLVM/header/builtins handoff
`/mnt/build/llvm/handoffs/ia16-7c0a6c568bd6-flags-20261024`.

```sh
. /mnt/build/llvm/handoffs/ia16-dos-b850f444af6b-cpu241-20261024/profile.sh
ia16_clang_tiny -Oz -c hello.c -o hello.o
ia16_link_tiny hello.o -o HELLO.COM
ia16_clang_small -Oz -c hello.c -o hello-small.o
ia16_link_small hello-small.o -o HELLO.EXE
```

This is an incremental runtime repair. The maintained Ruby helper
`libgloss/ia16/tools/rebuild-clang-cpu-classifier.rb` generates Ninja targets
`stage-candidate` and `seal`. It compiles `dos-uname-impl.S` from source,
rebuilds each 46-member DOS archive from the new object and 45 independently
verified baseline objects, stages the current queried compiler-rt builtins,
and regenerates the absolute-path consumer profile. It preserves the baseline
libc, headers and startup objects; this is not a complete newlib rebuild or
repeat of every historical runtime acceptance test. The original f0add85
prefix and source checkout remain unchanged.

The real-mode `__ia16_get_hw_cpu` repair selects the computed stack-alias
segment, restores the modified probe byte, and preserves entry DS and FLAGS
on every return path. It also makes the NEC stack-byte probe use SS while
saving the caller's DS. The protected-mode constant-result path is unchanged.
The existing declaration is `unsigned __ia16_get_hw_cpu(void)`; results remain
0 = 8086/8088, 1 = 80186/80188, 2 = NEC V20/V30, 3 = 286 or newer. It does not
identify individual 386+ processors or establish CPUID availability. See
[IA16Flags.md](IA16Flags.md) for the separate qualified FLAGS interface.

Qualification records under `/mnt/build/llvm/issue241-runtime-20261024` include:

- The original source reproduces data corruption on 86Box's Intel 8086:
  a separate DS:0000 canary changes from `0x5aa5` to `0x5aa4`.
- The repaired helper passes all 16 stack-alignment residues on the Intel
  8086, NEC V20 and NEC V30 profiles, checking the class and DS,
  IF/DF and data preservation. Fourteen residues additionally check the probe
  scratch-byte marker; the other two overlap legitimate earlier stack writes.
  Actual emulator CPU identity and RAM receipts are retained. V30 uses an
  8086-package-compatible board profile, not original PC1512 hardware.
- DOSBox-X 80186 and 286 runs return classes 1 and 3. Normal C tiny COM and
  small MZ consumers use the staged profile, CRT and complete libraries on
  its 8086 model. All four DOS runs record the expected marker and zero guest
  exit status separately from emulator shutdown.
- The staged object is byte-identical to the qualified regression object.
  The packaging helper's six tests pass with 42 assertions. Its `seal` target
  checks the unchanged candidate tree against the external VM receipt.

The small MZ log includes DOSBox-X's `stack underflow/wrap at EXEC` message:
the preserved linker script intentionally sets initial SP to zero for a
full-segment stack, and DOSBox-X logs this when the MZ header's SP is below
four. The guest's output and zero-exit receipts are checked independently.

These are emulator results, not physical-hardware or NMI qualification. CLI
protects the temporary segment/probe state against maskable interrupts.
The immutable prefix has a companion manifest at
`/mnt/build/llvm/handoffs/ia16-dos-b850f444af6b-cpu241-20261024.json`;
it retains the candidate, acceptance and seal records (SHA-256
`d2a62ec68e0aaa8fe5d6929a375b3ee699e78d265858213471342ddd35e09f08`).
Small and tiny archive
SHA-256 values are, respectively:

```text
bae062bc32e4557024774131a1c4428d0f8cbd61ffcfd81c558cfb20e01b8fea
359b0f39d865e2ea761108cee9a0ea5f391200225d2dcb11f65d1a8bb9f990b7
```

## Historical baseline inputs

- LLVM integration: `9e816ba3c1a92ac3d906c35abe5fc69ab9543e82` (`metachicken`).
- Runtime source: [ChickenParts/ia16-newlib, f0add85](https://github.com/ChickenParts/ia16-newlib/commit/f0add853331c830ecf0d14d107f6b51e4a0abb13).
- Tool snapshot: `/mnt/build/ia16-tools-9e816ba3`.
- Installed runtime: `/mnt/build/ia16-dos-runtime-f0add85`.
- Build record: `/mnt/build/ia16-dos-runtime-f0add85-build/build-profile.json`.
- Preen integration: [616f8ef](https://github.com/ChickenParts/preen/commit/616f8efccfccf6a3de99d18793c99527d456e5d1) on `metachicken`.
- Handoff hashes and test records: `/mnt/build/ia16-runtime-handoff-20260915`.

The tool manifest records individual binaries and source content. Clang and llc
include the segment-copy fix; LLD includes the binary load-address and explicit
segmented-memory fixes. The copied tool snapshot is independent of subsequent
builds. Clang SHA-256 is
`58fde629c77961ee1be4bf691db4c07a07b1530d4fdf8ccd94ebb4dc7ced0178`;
LLD SHA-256 is
`42ec43543924aae9de0760fa84c798fbc03db0e937aa4286f35270ef7ac425db`.
The complete builtins archive has SHA-256
`5e7a276f83dba0f1eef57e0c5c129f39adfe9ce154c5d1d73b3ebcec123ef23e`.

## Historical baseline build and use

The runtime's `libgloss/ia16/tools/build-clang-sysroot.py` rebuilds from checked-in
configure scripts into new build/install directories and records every command,
source revision, tool hash and installed archive hash. See its
[build instructions](https://github.com/ChickenParts/ia16-newlib/blob/f0add853331c830ecf0d14d107f6b51e4a0abb13/libgloss/ia16/README.clang-build.md).
The generated profile intentionally names absolute tool and install paths;
rebuild the profile for a different installation location.

```sh
. /mnt/build/ia16-dos-runtime-f0add85/profile.sh
ia16_clang_tiny -Oz -c hello.c -o hello.o
ia16_link_tiny hello.o -o HELLO.COM
ia16_clang_small -Oz -c hello.c -o hello-small.o
ia16_link_small hello-small.o -o HELLO.EXE
```

This is the 8086, near-code cdecl ABI: 16-bit int, size_t and near pointers;
32-bit long; 64-bit long long and time_t. Libraries are built as GNU17 with
`-Oz`; consumer functions select GNU23 and emulated TLS. Ordered target/generic
headers precede compiler resource headers under `-nostdinc`. The header oracle
traces 80 headers and rejects host-header leakage, including incorrect DOS
PATH_MAX selection.

The linker functions select the matching real COM/MZ CRT and DOS archive,
newlib, libm and complete compiler-rt archive. Clang-mode scripts retain
constructor/destructor boundaries. Normal file, load-address and applicable
virtual-overlap checks remain enabled.

## Historical baseline validation and coverage

The committed package passed these DOSBox-X 8086 checks:

- COM/MZ entry, arguments, BSS and exact return status; heap alignment,
  resize/data preservation, overflow rejection, exhaustion and reuse; BX
  preservation; file creation/read/write/removal, environment and time:
  16 positive/negative runtime cases.
- Tiny/small installed startup, callback ordering and return/exit/_exit:
  12 cases. An independent EXEC parent verifies that direct _exit restores the
  runtime's timer vector while skipping application destructors. Installed CRT,
  timer and library objects are taken from the exact committed package.
- Long-long/truncated/floating formatting, soft-float normal/NaN arithmetic,
  abort trapping and rejecting controls, plus actual compiler-generated TLS
  backed by malloc: 12 cases on the exact committed package.
- Real preen information/API programs: repeated launches, 32 ownership cycles
  per API run, format/error checks, and an explicit failing control.

Maintained runtime tests live under newlib's `libgloss/ia16/tests`, including
`dos-crt`, `setjmp-bx`, `near-segment`, `initfini` and `emutls-dos`. The LLVM
`llvm/utils/ia16/softfloat-runtime` fixture builds and checks complete builtins.
Earlier guarded setjmp/register restoration and negative controls supplement
this package validation; they do not establish far-code ABI support.

## Historical baseline limits

Tiny/small near-code and near-data spaces are each bounded by 64 KB; the near
heap shares its data segment with static data and the stack. Minimum-size
optimization matters for substantial consumers. This profile does not establish
medium/far-code, DOS extender, C++ runtime, native ELF TLS, or multithreaded TLS
support. Emulated TLS is one lazy allocation per variable per DOS process;
process termination reclaims its storage. The validated format/service subset
above is not a claim of complete POSIX or every printf-format combination.

ChickenDOS's existing [loader issue #12](https://github.com/ChickenParts/ChickenDOS/issues/12)
truncates MZ modules above 64 KB. The larger initial preen binary reproduced
that exact cutoff even with a rebuilt compiler; this is separate from the
runtime. The smaller profile retains ordinary linker size checks and provides
a standalone consumer below that loader threshold. Full larger-module support
remains a ChickenDOS dependency.

The exact package's PREEN.EXE completed two launches on 86Box's 8088/IBM XT
model at 4.772728 MHz. Unchanged ChickenDOS source
`ccb8b0d37b65abcb20e24649bdab860071a8c9ae` was rebuilt with the pinned LLVM tools;
the optional CONFIG.SYS was omitted. Direct CGA capture showed DOS 3.33 and
`A:\COMMAND.COM` twice, both post-launch markers and the final COMMAND prompt.
The image-extracted executable independently matched SHA-256
`9842cb877ede03e5a67b3a7e8ef046136645093b09e26d596b8a6e5007d73eda`:
65,328 file bytes, with a 65,296-byte MZ module. The larger API probes were
validated under DOSBox-X and remain subject to the separate ChickenDOS loader
limit. LF-only output currently produces staircase indentation on ChickenDOS;
all fields and repeated launches were checked despite that presentation.

Local archives:

- `/mnt/build/ia16-dos-runtime-f0add85.tar.gz`, SHA-256
  `5ffa86b67a03ab99cb520f22b2cc34efc74df749a30deb9cb49e9b33302ae1ef`.
- `/mnt/build/ia16-tools-9e816ba3.tar.gz`, SHA-256
  `927b8a0a10e845dffa3e6d9d876be623c6945d072e3cfe825984c27824fbb262`.

This completes the staged runtime/standalone-consumer acceptance for LLVM #37;
it does not close ChickenDOS's larger-module loader issue.

## Stack protection providers

IA16 stack-protected code references `__stack_chk_guard` as a global object
containing a pointer-sized guard in the default data address space and calls
`__stack_chk_fail` on a mismatch. The linked runtime or application must supply
both symbols; the failure routine must not return. Guard initialization and
entropy are the provider's responsibility. The saved guard is on the stack and
uses the stack address space, including when DS and SS differ.
