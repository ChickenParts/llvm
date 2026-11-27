// REQUIRES: x86-registered-target
// RUN: rm -rf %t
// RUN: mkdir -p %t/bin %t/i586-pc-msdosdjgpp/bin %t/i586-pc-msdosdjgpp/lib %t/i586-pc-msdosdjgpp/sys-include
// RUN: touch %t/bin/i586-pc-msdosdjgpp-gcc %t/bin/i586-pc-msdosdjgpp-g++
// RUN: touch %t/i586-pc-msdosdjgpp/bin/ld %t/i586-pc-msdosdjgpp/bin/stubify
// RUN: touch %t/i586-pc-msdosdjgpp/lib/crt0.o %t/i586-pc-msdosdjgpp/lib/libc.a
// RUN: touch %t/i586-pc-msdosdjgpp/lib/libm.a
// RUN: mkdir -p %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0
// RUN: touch %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0/libgcc.a %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0/libstdc++.a
// RUN: mkdir -p %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0/include/c++/i586-pc-msdosdjgpp %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0/include/c++/backward
// RUN: touch %t/lib/gcc/i586-pc-msdosdjgpp/12.2.0/include/c++/typeinfo
// RUN: touch %t/GO32V205.EXE
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### %s -Ltest -lm -Wl,-Map,program.map -o program.exe 2>&1 | FileCheck %s --check-prefix=C
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -x c++ %s -o program.exe 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -x c++ %s -o program.exe 2>&1 | FileCheck %s --check-prefix=CXX-ARGS
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -fsyntax-only -v -x c++ -include typeinfo %s 2>&1 | FileCheck %s --check-prefix=TYPEINFO
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-cxa-atexit -x c++ %s 2>&1 | FileCheck %s --check-prefix=CXX-CXA-OVERRIDE
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -nostdinc -x c++ %s 2>&1 | FileCheck %s --check-prefix=CXX-NOSTDINC
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -nostdlibinc -x c++ %s 2>&1 | FileCheck %s --check-prefix=CXX-NOSTDLIBINC
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -nostdinc++ -x c++ %s 2>&1 | FileCheck %s --check-prefix=CXX-NOSTDINCXX
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -nostdinc -c %s 2>&1 | FileCheck %s --check-prefix=NOSTDINC
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -static -no-pie -nostdlib %s 2>&1 | FileCheck %s --check-prefix=STATIC
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-ld=lld -Wl,--go32-stub=%t/GO32V205.EXE -Wl,-Map,program.map %s -o program.exe 2>&1 | FileCheck %s --check-prefix=LLD
// RUN: %clangxx --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-ld=lld -Wl,--go32-stub=%t/GO32V205.EXE -x c++ %s -o program.exe 2>&1 | FileCheck %s --check-prefix=LLDXX
// RUN: %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-ld=lld -nostdlib -Wl,--go32-stub=%t/GO32V205.EXE %s -o program.exe 2>&1 | FileCheck %s --check-prefix=LLD-NOSTDLIB
// RUN: not %clang --target=i386-pc-msdosdjgpp --gcc-toolchain=%t -### -fuse-ld=lld %s 2>&1 | FileCheck %s --check-prefix=LLD-NOSTUB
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
// CXX-ARGS-DAG: "-internal-isystem" "{{[^"]*}}/12.2.0/include/c++"
// CXX-ARGS-DAG: "-internal-isystem" "{{[^"]*}}/12.2.0/include/c++/i586-pc-msdosdjgpp"
// CXX-ARGS-DAG: "-internal-isystem" "{{[^"]*}}/12.2.0/include/c++/backward"
// CXX-ARGS-DAG: "-fno-use-cxa-atexit"
// CXX-ARGS-DAG: "-nostdsysteminc"
// TYPEINFO: #include <...> search starts here:
// TYPEINFO: {{.*}}/12.2.0/include/c++
// TYPEINFO-NOT: fatal error:
// CXX-CXA-OVERRIDE: "-cc1"
// CXX-CXA-OVERRIDE-NOT: "-fno-use-cxa-atexit"
// CXX-NOSTDINC: "-cc1"
// CXX-NOSTDINC-NOT: "/include/c++"
// CXX-NOSTDLIBINC: "-cc1"
// CXX-NOSTDLIBINC-NOT: "/include/c++"
// CXX-NOSTDLIBINC-NOT: "sys-include"
// CXX-NOSTDINCXX: "-cc1"
// CXX-NOSTDINCXX-NOT: "/include/c++"
// NOSTDINC-NOT: sys-include
// NOSTDINC: "-cc1"
// NOSTDINC-NOT: sys-include
// STATIC: "{{[^"]*}}i586-pc-msdosdjgpp-gcc"
// STATIC-SAME: "-static" "-no-pie" "-nostdlib"
// LLD: "{{.*}}ld.lld" "-m" "i386go32" "-o" "program.exe"
// LLD-SAME: "-L" "{{[^\"]*}}i586-pc-msdosdjgpp/lib"
// LLD-SAME: "{{[^\"]*}}i586-pc-msdosdjgpp/lib/crt0.o"
// LLD-SAME: "--go32-stub={{[^\"]*}}GO32V205.EXE"
// LLD-SAME: "-Map" "program.map"
// LLD-NOT: "--go32-stub=
// LLD-NOT: "-Map"
// LLD-NOT: "-Wl,
// LLD-SAME: "{{[^\"]*}}libgcc.a"
// LLD-SAME: "{{[^\"]*}}i586-pc-msdosdjgpp/lib/libc.a"
// LLD-NOSTUB: requires one existing -Wl,--go32-stub=<path> argument
// LLDXX: "{{.*}}ld.lld" "-m" "i386go32" "-o" "program.exe"
// LLDXX-SAME: "{{[^\"]*}}i586-pc-msdosdjgpp/lib/crt0.o"
// LLDXX-SAME: "{{[^\"]*}}libstdc++.a"
// LLDXX-SAME: "{{[^\"]*}}i586-pc-msdosdjgpp/lib/libm.a"
// LLDXX-SAME: "{{[^\"]*}}libgcc.a"
// LLDXX-SAME: "{{[^\"]*}}i586-pc-msdosdjgpp/lib/libc.a"
// LLDXX-NOT: "i586-pc-msdosdjgpp-g++"
// LLDXX-NOT: "stubify"
// LLD-NOSTDLIB: "{{.*}}ld.lld" "-m" "i386go32" "-o" "program.exe"
// LLD-NOSTDLIB-NOT: "crt0.o"
// LLD-NOSTDLIB-NOT: "libgcc.a"
// LLD-NOSTDLIB-NOT: "libc.a"
// LTO: error: 'i386-pc-msdosdjgpp': unable to pass LLVM bit-code files to linker
// MISSING: error: '{{[^']*}}missing' does not contain a GCC installation
