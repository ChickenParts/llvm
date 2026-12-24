// RUN: mkdir -p %t/stage/bin %t/stage/i386-pc-windows-gnu/include %t/stage/i386-pc-windows-gnu/lib
// RUN: cp %S/../../config/win95-i386.cfg %t/stage/bin/win95-i386.cfg
// RUN: touch %t/stage/i386-pc-windows-gnu/win95-sdk.version
// RUN: touch %t/stage/i386-pc-windows-gnu/include/stdio.h
// RUN: touch %t/stage/i386-pc-windows-gnu/lib/crt2.o %t/stage/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a %t/stage/i386-pc-windows-gnu/lib/libmsvcrt40.a %t/stage/i386-pc-windows-gnu/lib/libkernel32.a
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -std=c23 -### %s -o %t/stage/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=PROFILE -DROOT=%t/stage --implicit-check-not=-lgcc --implicit-check-not=-lmingw32 --implicit-check-not=-lmingwex --implicit-check-not=-ladvapi32 --implicit-check-not=-lshell32 --implicit-check-not=-luser32
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -print-file-name=crt2.o | FileCheck %s --check-prefix=CRTQUERY -DROOT=%t/stage
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -print-file-name=libclang_rt.builtins-i386.a | FileCheck %s --check-prefix=RTQUERY -DROOT=%t/stage
// RUN: %clang --target=i386-pc-windows-gnu --sysroot=%t/stage/i386-pc-windows-gnu -print-libgcc-file-name | FileCheck %s --check-prefix=LIBGCCQUERY -DROOT=%t/stage
// RUN: not %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -shared -### %s -o %t/stage/HELLO.DLL 2>&1 | FileCheck %s --check-prefix=SHARED
// RUN: not %clangxx --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -### %s -o %t/stage/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -municode -### %s -o %t/stage/UNICODE.EXE 2>&1 | FileCheck %s --check-prefix=UNICODE
// RUN: not %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -pg -### %s -o %t/stage/PROFILED.EXE 2>&1 | FileCheck %s --check-prefix=PROFILED
// RUN: %clang --target=i386-pc-windows-gnu -### %s -o %t/GENERAL.EXE 2>&1 | FileCheck %s --check-prefix=GENERAL
// RUN: mv %t/stage %t/relocated
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/relocated/bin/win95-i386.cfg -std=c23 -### %s -o %t/relocated/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=RELOCATED -DROOT=%t/relocated --implicit-check-not=-lgcc --implicit-check-not=-lmingw32 --implicit-check-not=-lmingwex --implicit-check-not=-ladvapi32 --implicit-check-not=-lshell32 --implicit-check-not=-luser32
// RUN: %clang --target=i386-pc-windows-gnu --sysroot=%t/relocated/i386-pc-windows-gnu -print-libgcc-file-name | FileCheck %s --check-prefix=RELOCATED-QUERY -DROOT=%t/relocated

int main(void) { return 37; }

// PROFILE: Configuration file: [[ROOT]]/bin/win95-i386.cfg
// PROFILE: "-cc1" "-triple" "i386-pc-windows-gnu"
// PROFILE-SAME: "-target-cpu" "i386"
// PROFILE-SAME: "-internal-isystem" "[[ROOT]]/bin/../i386-pc-windows-gnu/include"
// PROFILE: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe"
// PROFILE-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2.o"
// PROFILE-SAME: "-L[[ROOT]]/bin/../i386-pc-windows-gnu/lib"
// PROFILE-SAME: "--major-os-version" "4" "--minor-os-version" "0"
// PROFILE-SAME: "--major-subsystem-version" "4" "--minor-subsystem-version" "0"
// PROFILE-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a"
// PROFILE-SAME: "-lmsvcrt40" "-lkernel32"
// CRTQUERY: [[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2.o
// RTQUERY: [[ROOT]]/bin/../i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a
// LIBGCCQUERY: [[ROOT]]/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a
// SHARED: error: unsupported option '-shared' for target 'i386-pc-windows-gnu (Win95 standalone SDK)'
// CXX: error: unsupported option '-stdlib' for target 'i386-pc-windows-gnu (Win95 standalone SDK)'
// UNICODE: error: unsupported option '-municode' for target 'i386-pc-windows-gnu (Win95 standalone SDK)'
// PROFILED: error: unsupported option '-pg' for target 'i386-pc-windows-gnu (Win95 standalone SDK)'
// GENERAL: "-lmingw32"
// GENERAL: "-lmingwex"
// GENERAL: "-lmsvcrt"
// GENERAL: "-ladvapi32"
// GENERAL: "-lshell32"
// GENERAL: "-luser32"
// GENERAL: "-lkernel32"
// RELOCATED: Configuration file: [[ROOT]]/bin/win95-i386.cfg
// RELOCATED: "-cc1" "-triple" "i386-pc-windows-gnu"
// RELOCATED: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe"
// RELOCATED-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2.o"
// RELOCATED-SAME: "--major-os-version" "4" "--minor-os-version" "0"
// RELOCATED-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a"
// RELOCATED-SAME: "-lmsvcrt40" "-lkernel32"
// RELOCATED-QUERY: [[ROOT]]/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a
