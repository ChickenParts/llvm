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

Guest/emulator and linker audits are running separately. Their pinned inputs,
ABI evidence, precise linker decomposition, and execution results will be
recorded here as they are verified.
