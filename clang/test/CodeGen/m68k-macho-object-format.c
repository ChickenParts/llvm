// REQUIRES: m68k-registered-target
// RUN: %clang --target=m68k-unknown-linux-gnu -fobject-format=macho -mcpu=M68040 -c %s -o %t.macho
// RUN: llvm-readobj --file-headers %t.macho | FileCheck %s --check-prefix=MACHO
// RUN: %clang --target=m68k-unknown-unknown-macho -fobject-format=elf -mcpu=M68040 -c %s -o %t.elf
// RUN: llvm-readobj --file-headers %t.elf | FileCheck %s --check-prefix=ELF
// MACHO: Format: Mach-O 32-bit m68k
// MACHO: CpuType: MC680x0 (0x6)
// MACHO: CpuSubType: CPU_SUBTYPE_MC68040 (0x2)
// ELF: Format: elf32-m68k

int next_format_value = 42;
