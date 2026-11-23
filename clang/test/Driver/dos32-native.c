// RUN: split-file %s %t
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### %t/hello.c -o HELLO.EXE 2>&1 | FileCheck %s --check-prefix=NATIVE --implicit-check-not=elf_ia16 --implicit-check-not=djgpp --implicit-check-not=libgcc --implicit-check-not=-ffreestanding --implicit-check-not=/usr/include --implicit-check-not=/usr/local/include
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -r %t/hello.c -o combined.o 2>&1 | FileCheck %s --check-prefix=RELOC --implicit-check-not=loader.o --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: %clang --target=i386-pc-msdos -resource-dir %t/resource -### -nostdlib %t/hello.c -o NOCRT.EXE 2>&1 | FileCheck %s --check-prefix=NOCRT --implicit-check-not=crt0.o --implicit-check-not=libdos32_runtime.a
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/missing -### %t/hello.c 2>&1 | FileCheck %s --check-prefix=MISSING
// RUN: not %clang --target=i386-pc-msdos -resource-dir %t/resource -### -shared %t/hello.c 2>&1 | FileCheck %s --check-prefix=SHARED

// NATIVE: "-triple" "i386-pc-msdos"
// NATIVE-SAME: "-nostdsysteminc"
// NATIVE-SAME: "-target-cpu" "i386"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}include"
// NATIVE-SAME: "-internal-isystem" "{{[^"]*}}resource{{[/\\]}}lib{{[/\\]}}dos32{{[/\\]}}include"
// NATIVE: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "HELLO.EXE" "--oformat=binary"
// NATIVE-SAME: "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o" "{{[^"]*}}crt0.o"
// NATIVE-SAME: "{{[^"]*}}hello-{{[^"]*}}.o" "{{[^"]*}}libdos32_runtime.a"
// RELOC: "{{[^"]*}}ld.lld{{(\.exe)?}}" "-m" "elf_i386" "-o" "combined.o" "-r"
// NOCRT: "-o" "NOCRT.EXE" "--oformat=binary" "-T" "{{[^"]*}}dos32.ld" "{{[^"]*}}loader.o"
// MISSING: error: no such file or directory: '{{.*}}dos32.ld'
// MISSING: error: no such file or directory: '{{.*}}loader.o'
// MISSING: error: no such file or directory: '{{.*}}crt0.o'
// MISSING: error: no such file or directory: '{{.*}}libdos32_runtime.a'
// SHARED: error: unsupported option '-shared' for target 'i386-pc-msdos'

//--- hello.c
int main(void) { return 0; }

//--- resource/lib/dos32/dos32.ld
//--- resource/lib/dos32/loader.o
//--- resource/lib/dos32/crt0.o
//--- resource/lib/dos32/libdos32_runtime.a
