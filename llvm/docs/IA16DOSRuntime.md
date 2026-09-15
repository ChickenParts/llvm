# IA16 DOS runtime handoff

The maintained near-pointer DOS runtime is the ChickenParts IA16 newlib port.
Consumers use its target headers, startup objects, libraries and complete
compiler-rt builtins together. Preen uses this runtime rather than a private libc.

## Pinned inputs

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

## Build and use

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

## Validation and coverage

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

## Limits

Tiny/small near-code and near-data spaces are each bounded by 64 KiB; the near
heap shares its data segment with static data and the stack. Minimum-size
optimization matters for substantial consumers. This profile does not establish
medium/far-code, DOS extender, C++ runtime, native ELF TLS, or multithreaded TLS
support. Emulated TLS is one lazy allocation per variable per DOS process;
process termination reclaims its storage. The validated format/service subset
above is not a claim of complete POSIX or every printf-format combination.

ChickenDOS's existing [loader issue #12](https://github.com/ChickenParts/ChickenDOS/issues/12)
truncates MZ modules above 64 KiB. The larger initial preen binary reproduced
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
