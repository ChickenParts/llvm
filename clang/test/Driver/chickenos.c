// UNSUPPORTED: system-windows

/// mlibc: lld, the _chickenos emulation (OSABI 42), our crt objects, libc, then
/// the compiler-rt builtins, crtn last; /lib/ld.so unless -static.
// RUN: %clang -### %s --target=x86_64-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   --rtlib=compiler-rt 2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=elf_x86_64_chickenos
// RUN: %clang -### %s --target=riscv64-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=elf64lriscv_chickenos
// RUN: %clang -### %s --target=aarch64-unknown-chickenos-mlibc -static \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,STATIC -DEMU=aarch64elf_chickenos
// RUN: %clang -### %s --target=m68k-unknown-chickenos-mlibc -static \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,STATIC -DEMU=m68kchickenos
// RUN: %clang -### %s --target=i386-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=elf_i386_chickenos
// RUN: %clang -### %s --target=powerpc-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=elf32ppc_chickenos
// RUN: %clang -### %s --target=riscv32-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=elf32lriscv_chickenos
// RUN: %clang -### %s --target=arm-unknown-chickenos-mlibc \
// RUN:   --sysroot=%S/Inputs/chickenos_tree -resource-dir=%S/Inputs/resource_dir \
// RUN:   2>&1 | FileCheck %s --check-prefixes=MLIBC,DYN -DEMU=armelf_chickenos

// MLIBC:      "-internal-externc-isystem" "{{[^"]*}}chickenos_tree{{/|\\\\}}usr{{/|\\\\}}include"
// MLIBC:      "{{[^"]*}}ld.lld"
// MLIBC-SAME: "-m" "[[EMU]]"
// STATIC-SAME: "-static"
// DYN-NOT:    "-static"
// DYN-SAME:   "-dynamic-linker" "/lib/ld.so"
// MLIBC-SAME: "{{[^"]*}}usr{{/|\\\\}}lib{{/|\\\\}}crt1.o" "{{[^"]*}}usr{{/|\\\\}}lib{{/|\\\\}}crti.o"
// MLIBC-SAME: "-lc" "{{[^"]*}}libclang_rt.builtins{{[^"]*}}.a"
// MLIBC-SAME: "{{[^"]*}}usr{{/|\\\\}}lib{{/|\\\\}}crtn.o"
// MLIBC-NOT:  crtbegin
// MLIBC-NOT:  -lgcc

/// A non-lld linker gets the plain emulation: it does not know the suffix.
// RUN: %clang -### %s --target=m68k-unknown-chickenos-mlibc -fuse-ld=bfd -nostdlib \
// RUN:   --sysroot=%S/Inputs/chickenos_tree 2>&1 | FileCheck %s --check-prefix=BFD
// BFD: "-m" "m68kelf"

/// -nostdlib drops the start files and libraries.
// RUN: %clang -### %s --target=x86_64-unknown-chickenos-mlibc -nostdlib \
// RUN:   --sysroot=%S/Inputs/chickenos_tree 2>&1 | FileCheck %s --check-prefix=NOSTDLIB
// NOSTDLIB:     "-m" "elf_x86_64_chickenos"
// NOSTDLIB-NOT: crt1.o
// NOSTDLIB-NOT: "-lc"

/// glibc (-gnu): its own interpreter.
// RUN: %clang -### %s --target=x86_64-unknown-chickenos-gnu \
// RUN:   --sysroot=%S/Inputs/chickenos_tree 2>&1 | FileCheck %s --check-prefix=GNU
// GNU: "-m" "elf_x86_64_chickenos"
// GNU: "-dynamic-linker" "/lib64/ld-chickenos-x86-64.so.1"

/// A cross compile with no --sysroot (the ChickenOS kernel) sees none of the
/// build host's headers or libraries.
// RUN: %clang -### %s --target=x86_64-unknown-chickenos -nostdlib -static \
// RUN:   -resource-dir=%S/Inputs/resource_dir 2>&1 | FileCheck %s --check-prefix=NOSYSROOT
// NOSYSROOT:     "-cc1"
// NOSYSROOT-NOT: "/usr/include"
// NOSYSROOT:     "{{[^"]*}}ld.lld"
// NOSYSROOT-NOT: "-L/usr/lib"
// NOSYSROOT-NOT: "-L/lib"
// NOSYSROOT-NOT: "-dynamic-linker"
