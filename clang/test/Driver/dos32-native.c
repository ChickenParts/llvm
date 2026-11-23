// RUN: split-file %s %t
// RUN: %clang --target=i386-pc-msdos -E -dM %t/hello.c | FileCheck %s --check-prefix=MACROS --implicit-check-not=__DJGPP__ --implicit-check-not=__GO32__
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.c -o HELLO.EXE 2>&1 | FileCheck %s --check-prefix=NATIVE --implicit-check-not=elf_ia16 --implicit-check-not=djgpp --implicit-check-not=libgcc --implicit-check-not=-ffreestanding --implicit-check-not=/usr/include --implicit-check-not=/usr/local/include
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -r %t/hello.c -o combined.o 2>&1 | FileCheck %s --check-prefix=RELOC --implicit-check-not=loader.o --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nostdlib %t/hello.c -o NOCRT.EXE 2>&1 | FileCheck %s --check-prefix=NOCRT --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: %clangxx --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.cpp -o HELLO.EXE 2>&1 | FileCheck %s --check-prefix=CXX --implicit-check-not=libstdc++ --implicit-check-not=libgcc
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/missing -### %t/hello.c 2>&1 | FileCheck %s --check-prefix=MISSING
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/resource -### -shared %t/hello.c 2>&1 | FileCheck %s --check-prefix=SHARED

// MACROS: #define __MSDOS__ 1
// NATIVE: "-triple" "i386-pc-msdos"
// NATIVE-SAME: "-nostdsysteminc"
// NATIVE-SAME: "-target-cpu" "i386"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}include"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32{{[/\\]}}include"
// NATIVE: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "HELLO.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections"
// NATIVE-SAME: "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o" "{{[^"]*}}crt0.o"
// NATIVE-SAME: "{{[^"]*}}hello-{{[^"]*}}.o" "{{[^"]*}}libdos32_runtime.a" "{{[^"]*}}libclang_rt.builtins-i386.a"
// RELOC: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "combined.o" "-r"
// NOCRT: "-o" "NOCRT.EXE" "--oformat=binary" "--eh-frame-hdr" "--gc-sections" "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o"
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

//--- resource/lib/dos32/dos32.ld
//--- resource/lib/dos32/loader.o
//--- resource/lib/dos32/crt0.o
//--- resource/lib/dos32/libdos32_runtime.a
//--- resource/lib/dos32/libclang_rt.builtins-i386.a
//--- resource/lib/dos32/libc++.a
//--- resource/lib/dos32/libc++abi.a
//--- resource/lib/dos32/libunwind.a
