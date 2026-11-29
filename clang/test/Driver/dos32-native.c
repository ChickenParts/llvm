// RUN: split-file %s %t
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -Wl,--defsym=__dos32_mmap_size=0x2000000 %t/hello.c -o MMAP.EXE 2>&1 | FileCheck %s --check-prefix=MMAP-DEFSYM
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -Xlinker --defsym -Xlinker __dos32_mmap_size=0x4000000 %t/hello.c -o MMAP.EXE 2>&1 | FileCheck %s --check-prefix=MMAP-SPLIT
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -r -Wl,--defsym,__dos32_mmap_size=0x2000000 %t/hello.c -o MMAP.o 2>&1 | FileCheck %s --check-prefix=MMAP-RELOC --implicit-check-not=dos32.ld
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -Wl,--defsym=__dos32_heap_size=0x1800000 -Xlinker --defsym -Xlinker __dos32_stack_size=0x80000 -Wl,--defsym,__dos32_user_symbol=0x1234 %t/hello.c -o HEAP.EXE 2>&1 | FileCheck %s --check-prefix=DEFSYM
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.c -o DEFAULT.EXE 2>&1 | FileCheck %s --check-prefix=DEFAULT --implicit-check-not=--defsym
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -r -Wl,--defsym,__dos32_heap_size=0x1800000 %t/hello.c -o RELOC-DEFSYM.o 2>&1 | FileCheck %s --check-prefix=RELOC-DEFSYM --implicit-check-not=dos32.ld --implicit-check-not=loader.o --implicit-check-not=crt0.o
// RUN: %clang --target=i386-pc-msdos -E -dM %t/hello.c | FileCheck %s --check-prefix=MACROS --implicit-check-not=__DJGPP__ --implicit-check-not=__GO32__
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.c -o HELLO.EXE 2>&1 | FileCheck %s --check-prefix=NATIVE --implicit-check-not=elf_ia16 --implicit-check-not=djgpp --implicit-check-not=libgcc --implicit-check-not=-ffreestanding --implicit-check-not=/usr/include --implicit-check-not=/usr/local/include
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -r %t/hello.c -o combined.o 2>&1 | FileCheck %s --check-prefix=RELOC --implicit-check-not=loader.o --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nostdlib %t/hello.c -o NOCRT.EXE 2>&1 | FileCheck %s --check-prefix=NOCRT --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -L %t/override %t/hello.c -lm %t/hello.c -### -o MATH.EXE 2>&1 | FileCheck %s --check-prefix=LIBM
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -Wl,-lm %t/hello.c -o WLM.EXE 2>&1 | FileCheck %s --check-prefix=WLM
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nodefaultlibs %t/hello.c -lm -o NODEFAULTS.EXE 2>&1 | FileCheck %s --check-prefix=LIBM-NODEFAULTS --implicit-check-not=libdos32_runtime.a --implicit-check-not=libclang_rt.builtins-i386.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nostdlib %t/hello.c -lm -o NOSTDLIB.EXE 2>&1 | FileCheck %s --check-prefix=LIBM-NOSTDLIB --implicit-check-not=libdos32_runtime.a --implicit-check-not=libclang_rt.builtins-i386.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nolibc %t/hello.c -lm -o NOLIBC.EXE 2>&1 | FileCheck %s --check-prefix=LIBM-NOLIBC --implicit-check-not=libdos32_runtime.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -c %t/math-user.c -o %t/math-user.o
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -c %t/math-provider.c -o %t/math-provider.o
// RUN: rm -f %t/resource/lib/dos32/DOS32.A && llvm-ar rcs %t/resource/lib/dos32/DOS32.A %t/math-provider.o
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -r %t/math-user.o -lm -o %t/math-linked.o
// RUN: llvm-nm %t/math-linked.o | FileCheck %s --check-prefix=LIBM-RESOLVED
// RUN: %clangxx --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.cpp -o HELLO.EXE 2>&1 | FileCheck %s --check-prefix=CXX --implicit-check-not=libstdc++ --implicit-check-not=libgcc
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/missing -### %t/hello.c 2>&1 | FileCheck %s --check-prefix=MISSING
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/resource -### -shared %t/hello.c 2>&1 | FileCheck %s --check-prefix=SHARED

// MMAP-DEFSYM: "--defsym=__dos32_mmap_size=0x2000000" "-T" "{{[^"]*}}dos32.ld"
// MMAP-SPLIT: "--defsym" "__dos32_mmap_size=0x4000000" "-T" "{{[^"]*}}dos32.ld"
// MMAP-RELOC: "-r" "-r" "--defsym" "__dos32_mmap_size=0x2000000"
// MACROS: #define __MSDOS__ 1
// NATIVE: "-triple" "i386-pc-msdos"
// NATIVE-SAME: "-nostdsysteminc"
// NATIVE-SAME: "-target-cpu" "i386"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}include"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32{{[/\\]}}include"
// NATIVE: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "HELLO.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections"
// NATIVE-SAME: "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o" "{{[^"]*}}crt0.o" "{{[^"]*}}hello-{{[^"]*}}.o" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// NATIVE-SAME: "{{[^"]*}}libdos32_runtime.a" "{{[^"]*}}libclang_rt.builtins-i386.a"
// DEFSYM: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "HEAP.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections" "--defsym=__dos32_heap_size=0x1800000" "--defsym" "__dos32_stack_size=0x80000" "-T" "{{[^"]*}}dos32.ld"
// DEFSYM-SAME: "{{[^"]*}}loader.o" "{{[^"]*}}crt0.o" "--defsym" "__dos32_user_symbol=0x1234" "{{[^"]*}}hello-{{[^"]*}}.o"
// DEFAULT: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "DEFAULT.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections"
// DEFAULT-SAME: "-T" "{{[^"]*}}dos32.ld"
// RELOC-DEFSYM: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "RELOC-DEFSYM.o" "-r" "-r" "--defsym" "__dos32_heap_size=0x1800000"
// RELOC-DEFSYM-SAME: "{{[^"]*}}hello-{{[^"]*}}.o"
// RELOC: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "combined.o" "-r"
// NOCRT: "-o" "NOCRT.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections" "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o"
// LIBM: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// LIBM-SAME: "-L{{[^"]*}}override" "{{[^"]*}}hello-{{[^"]*}}.o" "-lm" "{{[^"]*}}hello-{{[^"]*}}.o" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// WLM: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// WLM-SAME: "-lm" "{{[^"]*}}hello-{{[^"]*}}.o" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// LIBM-NODEFAULTS: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// LIBM-NODEFAULTS-SAME: "{{[^"]*}}hello-{{[^"]*}}.o" "-lm" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// LIBM-NOSTDLIB: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// LIBM-NOSTDLIB-SAME: "{{[^"]*}}hello-{{[^"]*}}.o" "-lm" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// LIBM-NOLIBC: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// LIBM-NOLIBC-SAME: "{{[^"]*}}hello-{{[^"]*}}.o" "-lm" "-L" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32"
// LIBM-RESOLVED-DAG: T math_user
// LIBM-RESOLVED-DAG: T sqrt
// CXX: "-internal-isystem" "{{[^"]*}}dos32{{[/\\]}}include{{[/\\]}}c++{{[/\\]}}v1"
// CXX: "{{[^"]*}}ld.lld{{(\.exe)?}}"
// CXX-SAME: "{{[^"]*}}libc++.a" "{{[^"]*}}libc++abi.a" "{{[^"]*}}libunwind.a" "{{[^"]*}}libdos32_runtime.a"
// CXX-SAME: "{{[^"]*}}libclang_rt.builtins-i386.a"
// MISSING: error: no such file or directory: '{{.*}}dos32.ld'
// MISSING: error: no such file or directory: '{{.*}}loader.o'
// MISSING: error: no such file or directory: '{{.*}}crt0.o'
// MISSING: error: no such file or directory: '{{.*}}libdos32_runtime.a'
// MISSING: error: no such file or directory: '{{.*}}libclang_rt.builtins-i386.a'
// SHARED: error: unsupported option '-shared' for target 'i386-pc-msdos'

//--- hello.c
int main(void) { return 0; }

//--- hello.cpp
int main() { return 0; }

//--- math-user.c
extern double sqrt(double);
double math_user(double value) { return sqrt(value); }

//--- math-provider.c
double sqrt(double value) { return value; }

//--- resource/lib/dos32/dos32.ld
//--- resource/lib/dos32/loader.o
//--- resource/lib/dos32/crt0.o
//--- resource/lib/dos32/libdos32_runtime.a
//--- resource/lib/dos32/libclang_rt.builtins-i386.a
//--- resource/lib/dos32/DOS32.A
//--- resource/lib/dos32/libm.a
INPUT ( DOS32.A )
//--- resource/lib/dos32/libc++.a
//--- resource/lib/dos32/libc++abi.a
//--- resource/lib/dos32/libunwind.a
