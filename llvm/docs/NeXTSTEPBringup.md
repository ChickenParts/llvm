# Native M68k NeXTSTEP bring-up

Tracking issue: https://github.com/ChickenParts/llvm/issues/14

The first milestone is a static C executable produced from native M68k Mach-O
objects and run on the existing NeXT black-hardware QEMU fork. Bryce approved
this milestone on 2026-09-29 and identified `/home/blanham/projects/NeXT` as the
local source of emulator, firmware, guest media, and historical references.
This does not claim complete NeXTSTEP/OPENSTEP platform support.

## Design and acceptance

Use LLVM's existing M68k instruction selector and generic Mach-O object writer.
Select the object format independently from the operating-system spelling;
initial low-level tests use an explicit Mach-O triple. Add the historical
M68k CPU metadata and ordinary absolute/PC-relative relocations from documented
Mach-O semantics. Reject unsupported relocations instead of converting an ELF
object or silently losing information. Preserve current ELF and modern Darwin
behavior.

LLD requires a separate historical-format tranche: M68k uses 32-bit big-endian
headers, sections, symbol tables and relocations, while the current Mach-O
linker primarily serves modern little-endian targets. Implement this through
format/architecture interfaces rather than an independent linker script.
The first executable must contain the load commands and M68k thread state that
the actual NeXT guest loader accepts. Historical guest objects and original
Mach headers are reference oracles; evaluate their licensing before any code
reuse.

The execution gate records exact LLVM/QEMU revisions, machine/CPU profile,
firmware hash, base-disk hash, compiler/linker commands, and guest output and
exit status. Verify base inputs and run only on a disposable overlay under
`/mnt/build/llvm/nextstep-bringup`. Preserve unrelated active emulator work and
existing guests. No firmware, disk images, credentials, or proprietary SDK
payloads are committed to LLVM.

## Implementation sequence

1. Pin a usable local emulator/guest profile and identify startup/syscall ABI
   evidence and an executable-transfer path. Read-only audit first; validate
   actual guest behavior before calling the milestone complete.
2. Implement native MC emission in
   `llvm/lib/Target/M68k/MCTargetDesc/M68kMachObjectWriter.cpp`, select it from
   `M68kAsmBackend.cpp`, and register it in the component CMake target.
   Add Mach-O assembler information in `M68kMCAsmInfo.{h,cpp}` and select it in
   `M68kMCTargetDesc.cpp`. Make `M68kTargetMachine.cpp` choose Mach-O object
   lowering, and make `TargetDataLayout.cpp` use Mach-O symbol mangling.
3. Add CPU/subtype and utility recognition through `BinaryFormat/MachO` and
   the object readers where needed. Test magic, endianness, CPU/subtype,
   sections, symbols, absolute/PC-relative relocations, local/external symbols,
   addends, and malformed/unsupported inputs with native MC and C compilation.
4. From the linker audit, implement the smallest proper LLD format and target
   changes needed for a static executable, with golden-format and relocation
   tests. First compare output against documented guest-loader requirements;
   then run the same executable in the pinned guest.
5. Add maintained Ninja/Ruby acceptance tooling and publish the exact commands
   and evidence. Rebase tested branch work into `metachicken`, push every
   commit, then incrementally update the shared compiler.

The current feature branch is `work/nextstep-m68k-native`, using the existing
isolated source `/mnt/build/llvm/worktrees/ia16-builtins` and candidate build
`/mnt/build/llvm/builds/ia16-builtins`. Despite their historical names these
already support X86 and M68k; do not create a fresh full LLVM build. Only the
coordinator runs Ninja or updates the shared compiler.

## Initial audit findings

At `47ee40c048b3`, the M68k assembler backend always selects the ELF writer,
M68k MC assembler information is ELF-only, target object lowering is ELF-only,
and the M68k data layout hard-codes ELF mangling. LLVM's generic Mach-O writer
already has big-endian serialization. LLD Mach-O currently registers X86_64,
ARM64 and ARM64_32 architecture implementations; this is not evidence of
historical M68k executable support.

### Guest format and ABI evidence

Read-only references under `/home/blanham/projects/NeXT/references` establish
the initial format and runtime requirements. These references are evidence,
not source code imported into LLVM; licensing of the historical NeXT linker
and assembler has not been established.

- `original-source/NeXTMach/mk-108.1/sys/machine.h` identifies CPU type 6,
  MC68030 subtype 1 and MC68040 subtype 2.
- `original-source/NeXTMach/mk-108.1/next/thread_status.h` defines normal
  thread-state flavor 1 with 18 32-bit words: eight data registers, eight
  address registers, a 16-bit padding field and 16-bit status register,
  followed by the 32-bit program counter. The original kernel loader accepts
  this through `LC_UNIXTHREAD`.
- `original-source/NeXTSrc/cc-31.1/ld/Makefile` uses an 8192-byte target page.
  `ld/layout.c` puts the executable entry point in the thread-state PC.
- `original-source/NeXTSrc/libc-34.1/libc/next/sys/SYS.h` and the kernel's
  `next/syscall_sw.h` establish Unix trap 4, syscall number in D0 and arguments
  in D1 onward. Write is syscall 4 and exit is syscall 1. This differs from
  Linux M68k and must be reflected in the smoke program's syscall wrappers.
- `original-source/NeXTSrc/cc-31.1/cc/config/tm-next.h` overrides the inherited
  M68k stack boundary to 32 bits. The inherited scalar and pointer alignment
  is 16 bits; argument slots are 32 bits. Historical return values, including
  pointers, use D0, whereas LLVM's current default M68k calling convention
  returns pointers in A0. Native Mach-O emission alone is therefore not a
  claim of ABI compatibility with an existing NeXT SDK. The first smoke
  program uses integer C returns and explicit assembly syscall wrappers.

The existing `mach-artifacts/mach_init` executable is a local format oracle.
At the baseline revision, `llvm-readobj` rejects it because CPU type 6 is
unknown to its `LC_UNIXTHREAD` validation. Object-reader acceptance of this
oracle and malformed thread-state rejection are part of the format gate.

### Linker implementation boundary

The first LLD gate is two native LLVM-generated objects linked into a static
`MH_EXECUTE`, with a cross-object relocation, resolved symbols and an explicit
entry point. Input records and output fields need explicit big-endian access;
adding a relocation target while retaining host-order structure casts would
produce corrupt files. Output uses historical load commands and
`LC_UNIXTHREAD`, without modern dyld or `LC_MAIN` requirements. Unsupported
dynamic linking, unwind and relocation forms must produce diagnostics.
Relocatable `-r` output is a later milestone: it is currently unimplemented
in LLD Mach-O and is not required by the initial execution gate.

Guest/emulator revisions, a usable boot profile, the safe executable-transfer
path, and execution results will be recorded as they are verified.

## Static smoke tooling

From the LLVM source root, build the SDK-independent smoke test with:

```sh
ruby llvm/utils/nextstep/build-static.rb \
  --toolchain /mnt/build/llvm/builds/ia16-builtins \
  --work-dir /mnt/build/llvm/nextstep-bringup/static
```

The script writes maintained Ninja rules and runs the `nextstep-static`
target. `--generate-only` writes the rules without running them, for inspection
or coordinated build scheduling. The normal target compiles `smoke.c`,
assembles `start.s`, links with `ld64.lld -arch m68k -static -e _start`, and
runs `check-static.rb`. No historical SDK or copied runtime is used.

The format checker validates the 32-bit big-endian executable header, CPU
metadata, segment bounds/page addresses and thread-state entry. It explicitly
reports guest execution as unchecked. Actual guest acceptance additionally
requires `LLVM-NEXTSTEP-STATIC-PASS` and shell exit status 0.

Initial scaffold verification on 2026-09-29: both Ruby scripts pass syntax
checks; Ninja accepts the generated rules in a dry run; the checker accepts
the independent `mach_init` oracle and rejects corrupted CPU metadata and
load-command counts. The startup instructions parse with the baseline M68k
assembler, and the C program compiles to M68k ELF assembly for ABI inspection.
These checks do not establish native Mach-O emission, linking, or execution;
those gates remain pending the compiler/linker implementation.

## Verified checkpoint, 2026-09-29

The candidate Clang emits native M68040 Mach-O C and assembly objects. The
M68k MC/codegen/thread-state suite passes all 186 tests; the Mach-O
MC/object/YAML subset passes 160 tests with 55 unsupported in the X86/M68k
build. Twenty relevant Clang tests pass, with one unsupported. The native
reader accepts the independent NeXT `mach_init` executable. These compiler
changes are pushed on `work/nextstep-m68k-native`.

The static C smoke links and passes the independent format checker. Linker
review found external PC-relative addend normalization and full-format M68040
PC-base defects, so this is not yet linker acceptance. The existing supported
Mach-O linker suite passes 280 tests, with 112 unsupported; the new M68k
fixture is still being completed.

The NeXT QEMU fork at `a69770301194d3ec4a0c08d3c253153d5f0c460a` was built
incrementally with Ninja using its matching libslirp revision
`ff3ef9605057acec212204b4313d9f9d3df8711e`, installed from source under
`/mnt/build/llvm/nextstep-bringup/libslirp-stage`. An obsolete fallback slirp
checkout caused API compile failures; selecting the matching external library
resolved them. The unused SDL image dependency was disabled to avoid its host
JPEG ABI link conflict; GTK remains enabled.

A fresh `next-cube`, 64 MB guest overlay passed the v66 ROM self-test, but
`bsd mach_kernel -s` failed reading the SCSI disk label. Guest execution is
not accepted. Evidence lives under
`/mnt/build/llvm/nextstep-bringup/guest-runs/initial`; the pinned firmware and
base disk SHA-256 values are verified by `llvm/utils/nextstep/guest.rb`.

### Addressing and linker acceptance update

The full-format M68040 EA encoder now uses the extension-word PC base;
branch32 encodings retain their field PC base. ELF PLT32 EA addends are
corrected to +2, and direct tests cover ELF and Mach-O. All 187 M68k tests
pass. LLD restores the expression addend from external M68k PC-relative input
fields before calculating the output displacement. The two-object static
link test now validates absolute references, an external BSR.W at nonzero
input offset, full-format LEA, historical load commands, and rejection of
dynamic, unwind and scattered-relocation inputs. It passes.

The final supported Mach-O linker run has 280 passes, 112 unsupported and one
ThinLTO `Invalid function record` failure. The failure reproduces using the
unchanged shared compiler and its own `opt`, independently of this feature.
It remains a baseline limitation, not a passing result.

Fresh guest overlays also reproduce ROM SCSI READ failure without instruction
counting and with explicitly configured 1024-byte disk blocks. No guest
program transfer or execution is accepted. QEMU profile investigation remains
the execution blocker; the original base media are preserved. Compiler/linker
checkpoints remain on the feature branch pending that gate.

## Guest execution acceptance, 2026-09-29

The initial native compilation/static-link/execution milestone passes on a
fresh NeXTSTEP 3.1 single-user overlay. The LLVM-produced `smoke` executable
printed `LLVM-NEXTSTEP-STATIC-PASS`; the following shell command reported
`LLVM_EXIT_STATUS=0`. The transferred executable was 16664 bytes.

The accepted emulator is the repair-worktree binary, SHA-256
`9c28d2bdbba309349ee9f9ccd8876efa5989c6c42d48b0878ff988c1be2f8a32`, built from
QEMU source `abc5cf34bda78282b016e45dca5f8eb55633e6fd` plus the uncommitted
SCSI DMA tail repair. This is not acceptance of the rebuilt main emulator:
its visible display gate remains open in the NeXT workstream. The repair
addresses completion gating which stranded the last eight bytes of ROM reads.
No QEMU patch is imported into LLVM, and no SPARC acceptance is claimed.

The test used `next-cube`, explicit `m68040`, 64 MB, original verified ROM and
base disk, a fresh writable overlay, 155 ns instruction counting and VM RTC.
A read-only QEMU TFTP export served the LLVM executable. In the guest:

```sh
ifconfig en0 128.135.11.2 netmask 255.255.255.0 up
cd /tmp
/usr/ucb/tftp
connect 128.135.11.1
binary
get smoke
quit
chmod 700 smoke
./smoke
echo LLVM_EXIT_STATUS=$?
```

The original root was already writable; `mount -uw /` is unsupported by this
NeXT userland and was unnecessary. TFTP and single-user boot are now directly
validated. Evidence and the immutable acceptance receipt are under
`/mnt/build/llvm/nextstep-bringup/guest-runs/repaired/`; `execution.png` shows
both the marker and exit status. The receipt records LLVM/QEMU revisions,
binary and input hashes, Ninja rules, and the external repair-patch hash.
This milestone does not establish complete NeXT SDK ABI, dynamic linking,
Objective-C, graphical Workspace, or OPENSTEP acceptance.
