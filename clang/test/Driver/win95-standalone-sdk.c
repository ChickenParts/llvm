// RUN: rm -rf %t
// RUN: mkdir -p %t/stage/bin %t/stage/i386-pc-windows-gnu/include %t/stage/i386-pc-windows-gnu/lib
// RUN: cp %S/../../config/win95-i386.cfg %t/stage/bin/win95-i386.cfg
// RUN: touch %t/stage/i386-pc-windows-gnu/win95-sdk.version
// RUN: touch %t/stage/i386-pc-windows-gnu/include/stdio.h
// RUN: touch %t/stage/i386-pc-windows-gnu/lib/crt2.o %t/stage/i386-pc-windows-gnu/lib/crt2-gui.o %t/stage/i386-pc-windows-gnu/lib/dllcrt2.o %t/stage/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a %t/stage/i386-pc-windows-gnu/lib/libmsvcrt40.a %t/stage/i386-pc-windows-gnu/lib/libkernel32.a %t/stage/i386-pc-windows-gnu/lib/libuser32.a
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -std=c23 -### %s -o %t/stage/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=PROFILE -DROOT=%t/stage --implicit-check-not=-lgcc --implicit-check-not=-lmingw32 --implicit-check-not=-lmingwex --implicit-check-not=-ladvapi32 --implicit-check-not=-lshell32
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -mwindows -### %s -o %t/stage/GUI.EXE 2>&1 | FileCheck %s --check-prefix=GUI -DROOT=%t/stage --implicit-check-not=crt2.o --implicit-check-not=dllcrt2.o
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -mwindows -mconsole -### %s -o %t/stage/CONSOLE.EXE 2>&1 | FileCheck %s --check-prefix=CONSOLE-LAST -DROOT=%t/stage --implicit-check-not=crt2-gui.o --implicit-check-not=dllcrt2.o
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -shared -### %s -o %t/stage/SHARED.DLL 2>&1 | FileCheck %s --check-prefix=SHARED -DROOT=%t/stage --implicit-check-not=--subsystem --implicit-check-not=/lib/crt2.o --implicit-check-not=crt2-gui.o
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -mdll -### %s -o %t/stage/MDLL.DLL 2>&1 | FileCheck %s --check-prefix=MDLL -DROOT=%t/stage --implicit-check-not=--subsystem --implicit-check-not=/lib/crt2.o --implicit-check-not=crt2-gui.o
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -mwindows -nostartfiles -### %s -o %t/stage/NOSTART.EXE 2>&1 | FileCheck %s --check-prefix=NOSTART -DROOT=%t/stage --implicit-check-not=crt2.o --implicit-check-not=crt2-gui.o --implicit-check-not=dllcrt2.o
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -mwindows -nodefaultlibs -### %s -o %t/stage/NODEFAULTS.EXE 2>&1 | FileCheck %s --check-prefix=NODEFAULTS -DROOT=%t/stage --implicit-check-not=-luser32 --implicit-check-not=-lkernel32 --implicit-check-not=-lmsvcrt40
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -print-file-name=crt2.o | FileCheck %s --check-prefix=CRTQUERY -DROOT=%t/stage
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -print-file-name=libclang_rt.builtins-i386.a | FileCheck %s --check-prefix=RTQUERY -DROOT=%t/stage
// RUN: %clang --target=i386-pc-windows-gnu --sysroot=%t/stage/i386-pc-windows-gnu -print-libgcc-file-name | FileCheck %s --check-prefix=LIBGCCQUERY -DROOT=%t/stage
// RUN: not %clangxx --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -### %s -o %t/stage/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=CXX
// RUN: not %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -municode -### %s -o %t/stage/UNICODE.EXE 2>&1 | FileCheck %s --check-prefix=UNICODE
// RUN: not %clang --target=i386-pc-windows-gnu --config=%t/stage/bin/win95-i386.cfg -pg -### %s -o %t/stage/PROFILED.EXE 2>&1 | FileCheck %s --check-prefix=PROFILED
// RUN: %clang --target=i386-pc-windows-gnu -### %s -o %t/GENERAL.EXE 2>&1 | FileCheck %s --check-prefix=GENERAL
// RUN: mv %t/stage %t/relocated
// RUN: %clang --target=i386-pc-windows-gnu --config=%t/relocated/bin/win95-i386.cfg -std=c23 -### %s -o %t/relocated/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=RELOCATED -DROOT=%t/relocated --implicit-check-not=-lgcc --implicit-check-not=-lmingw32 --implicit-check-not=-lmingwex --implicit-check-not=-ladvapi32 --implicit-check-not=-lshell32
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
// PROFILE-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// GUI: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe" "--subsystem" "windows"
// GUI-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2-gui.o"
// GUI-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// CONSOLE-LAST: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe" "--subsystem" "console"
// CONSOLE-LAST-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2.o"
// SHARED: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe" "--shared"
// SHARED-SAME: "-e" "_DllMainCRTStartup@12"
// SHARED-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/dllcrt2.o"
// SHARED-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// MDLL: ld.lld{{(\.exe)?}}" "--sysroot=[[ROOT]]/bin/../i386-pc-windows-gnu" "-m" "i386pe" "--dll"
// MDLL-SAME: "-e" "_DllMainCRTStartup@12"
// MDLL-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/dllcrt2.o"
// MDLL-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// NOSTART: "--subsystem" "windows"
// NOSTART-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// NODEFAULTS: "--subsystem" "windows"
// NODEFAULTS-SAME: "[[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2-gui.o"
// CRTQUERY: [[ROOT]]/bin/../i386-pc-windows-gnu/lib/crt2.o
// RTQUERY: [[ROOT]]/bin/../i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a
// LIBGCCQUERY: [[ROOT]]/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a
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
// RELOCATED-SAME: "-lmsvcrt40" "-luser32" "-lkernel32"
// RELOCATED-QUERY: [[ROOT]]/i386-pc-windows-gnu/lib/libclang_rt.builtins-i386.a

// RUN: touch %t/relocated/i386-pc-windows-gnu/win95-sdk-cxx.version
// RUN: %clangxx --target=i386-pc-windows-gnu --config=%t/relocated/bin/win95-i386.cfg -x c++ -### %s -o %t/HELLO.EXE 2>&1 | FileCheck %s --check-prefix=CXXSDK --implicit-check-not=-lgcc --implicit-check-not=-lmingw32 --implicit-check-not=-lmingwex --implicit-check-not=-lstdc++
// CXXSDK: "-cc1"
// CXXSDK-SAME: "-femulated-tls"
// CXXSDK-SAME: "-exception-model=sjlj"
// CXXSDK: "-lc++" "-lc++abi" "-lwin95crt" "-lllvmlibc" "-lunwind"
