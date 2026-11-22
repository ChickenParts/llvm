// REQUIRES: x86-registered-target
// RUN: rm -rf %t
// RUN: mkdir -p %t/bin %t/i586-pc-msdosdjgpp/bin %t/i586-pc-msdosdjgpp/lib %t/i586-pc-msdosdjgpp/sys-include
// RUN: touch %t/bin/i586-pc-msdosdjgpp-gcc %t/bin/i586-pc-msdosdjgpp-g++
// RUN: touch %t/i586-pc-msdosdjgpp/bin/ld %t/i586-pc-msdosdjgpp/bin/stubify
// RUN: touch %t/i586-pc-msdosdjgpp/lib/crt0.o %t/i586-pc-msdosdjgpp/lib/libc.a
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### %s -Ltest -lm -Wl,-Map,program.map -o program.exe 2>&1 | FileCheck %s --check-prefix=C
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -x c++ %s -o program.exe 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -nostdinc -c %s 2>&1 | FileCheck %s --check-prefix=NOSTDINC
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -static -no-pie -nostdlib %s 2>&1 | FileCheck %s --check-prefix=STATIC
// RUN: not %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-ld=lld %s 2>&1 | FileCheck %s --check-prefix=LLD
// RUN: not %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -flto %s 2>&1 | FileCheck %s --check-prefix=LTO
// RUN: not %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t/missing -### %s 2>&1 | FileCheck %s --check-prefix=MISSING

// C: "-cc1" "-triple" "i386-pc-msdosdjgpp"
// C-SAME: "-target-cpu" "i386"
// C-SAME: "-internal-isystem" "{{[^"]*}}i586-pc-msdosdjgpp{{[/\\]}}sys-include"
// C: "{{[^"]*}}i586-pc-msdosdjgpp-gcc"
// C-SAME: "-B"
// C-SAME: "-o" "program.exe"
// C-SAME: "-Ltest"
// C-SAME: "-lm"
// C-SAME: "-Wl,-Map,program.map"
// C-NOT: "elf_ia16"
// CXX: "{{[^"]*}}i586-pc-msdosdjgpp-g++"
// CXX-SAME: "-o" "program.exe"
// NOSTDINC-NOT: sys-include
// NOSTDINC: "-cc1"
// NOSTDINC-NOT: sys-include
// STATIC: "{{[^"]*}}i586-pc-msdosdjgpp-gcc"
// STATIC-SAME: "-static" "-no-pie" "-nostdlib"
// LLD: error: unsupported option '-fuse-ld=lld' for target 'i386-pc-msdosdjgpp'
// LTO: error: 'i386-pc-msdosdjgpp': unable to pass LLVM bit-code files to linker
// MISSING: error: '{{[^']*}}missing' does not contain a GCC installation
