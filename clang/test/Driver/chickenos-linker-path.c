// UNSUPPORTED: system-windows
// RUN: mkdir -p %t
// RUN: touch %t/ld %t/ld.lld %t/custom-linker
// RUN: chmod +x %t/ld %t/ld.lld %t/custom-linker
// RUN: %clang --target=x86_64-unknown-chickenos-mlibc -nostdlib --ld-path=%t/ld -### %s 2>&1 | FileCheck %s --check-prefix=PLAIN
// RUN: %clang --target=x86_64-unknown-chickenos-mlibc -nostdlib -fuse-ld=%t/ld.lld --ld-path=%t/ld -### %s 2>&1 | FileCheck %s --check-prefix=PLAIN
// RUN: %clang --target=x86_64-unknown-chickenos-mlibc -nostdlib --ld-path=%t/ld.lld -### %s 2>&1 | FileCheck %s --check-prefix=LLD
// RUN: %clang --target=x86_64-unknown-chickenos-mlibc -nostdlib -fuse-ld=lld --ld-path=%t/custom-linker -### %s 2>&1 | FileCheck %s --check-prefix=LLD
// RUN: %clang --target=x86_64-unknown-chickenos-mlibc -nostdlib -fuse-ld=ld -### %s 2>&1 | FileCheck %s --check-prefix=LLD
// PLAIN: "-m" "elf_x86_64"
// PLAIN-NOT: elf_x86_64_chickenos
// LLD: "-m" "elf_x86_64_chickenos"
