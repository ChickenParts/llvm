// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk %s 2>&1 | FileCheck %s --check-prefix=LINK --implicit-check-not=-platform_version --implicit-check-not=-macos_version_min --implicit-check-not=-dynamic --implicit-check-not=-lSystem --implicit-check-not='"/usr/lib/' --implicit-check-not='"-L/usr/lib/'
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -Wl,-e,wrapped_entry -e explicit_entry %s 2>&1 | FileCheck %s --check-prefix=ENTRY
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -c %s 2>&1 | FileCheck %s --check-prefix=COMPILE
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -mcpu=68030 -c %s 2>&1 | FileCheck %s --check-prefix=MC68030
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -S %s 2>&1 | FileCheck %s --check-prefix=ASSEMBLY
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -E %s 2>&1 | FileCheck %s --check-prefix=PREPROCESS
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -nostdlib %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=NOSTARTFILES
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=NODEFAULTLIBS
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld %s 2>&1 | FileCheck %s --check-prefix=SYSROOT
// RUN: not %clang -### --target=m68k-next-nextstep -arch x86_64 %s 2>&1 | FileCheck %s --check-prefix=ARCH-MISMATCH
// RUN: %clang -### --target=m68k-unknown-unknown-macho -fuse-ld=lld -nostdlib %s 2>&1 | FileCheck %s --check-prefix=GENERIC-MACHO
// RUN: mkdir -p %t/sdk31/usr/include/ansi %t/sdk31/usr/include/bsd %t/sdk31/lib
// RUN: touch %t/sdk31/lib/crt0.o %t/sdk31/lib/libsys_s.a
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk31 %s 2>&1 | FileCheck %s --check-prefix=SDK31
// RUN: mkdir -p %t/sdk31-mixed/usr/include/ansi %t/sdk31-mixed/usr/include/bsd %t/sdk31-mixed/usr/lib %t/sdk31-mixed/lib
// RUN: touch %t/sdk31-mixed/usr/lib/crt0.o %t/sdk31-mixed/lib/crt0.o %t/sdk31-mixed/lib/libsys_s.a
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk31-mixed %s 2>&1 | FileCheck %s --check-prefix=SDK31-MIXED
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk31-mixed -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=SDK31-STARTONLY

// LINK: "-triple" "m68k-next-nextstep"
// LINK: "-target-cpu" "M68040"
// LINK: "-internal-externc-isystem" "/nextstep-sdk/usr/include"
// LINK: ld64.lld
// LINK-SAME: "-static"
// LINK-SAME: "-arch" "m68k"
// LINK-SAME: "-syslibroot" "/nextstep-sdk"
// LINK-SAME: "-L/nextstep-sdk/usr/lib"
// LINK-SAME: "/nextstep-sdk/usr/lib/crt0.o"
// LINK-SAME: "-e" "start"
// LINK-SAME: "-lsys_s"
// COMPILE: "-triple" "m68k-next-nextstep"
// COMPILE: "-emit-obj"
// COMPILE: "-mrelocation-model" "static"
// COMPILE: "-target-cpu" "M68040"
// COMPILE-NOT: "-funwind-tables"
// COMPILE-NOT: ld64.lld

// MC68030: "-triple" "m68k-next-nextstep"
// MC68030: "-target-cpu" "M68030"

// ENTRY: ld64.lld
// ENTRY-SAME: "-e" "start"
// ENTRY-SAME: "-e" "wrapped_entry"
// ENTRY-SAME: "-e" "explicit_entry"

// ASSEMBLY: "-triple" "m68k-next-nextstep"
// ASSEMBLY-SAME: "-S"
// ASSEMBLY-SAME: "-target-cpu" "M68040"
// ASSEMBLY-NOT: ld64.lld

// PREPROCESS: "-triple" "m68k-next-nextstep"
// PREPROCESS-SAME: "-E"
// PREPROCESS-SAME: "-target-cpu" "M68040"
// PREPROCESS-SAME: "-internal-externc-isystem" "/nextstep-sdk/usr/include"
// PREPROCESS-NOT: ld64.lld

// NOSTDLIB: ld64.lld
// NOSTDLIB-NOT: "crt0.o"
// NOSTDLIB-NOT: "-lsys_s"

// NOSTARTFILES: ld64.lld
// NOSTARTFILES-NOT: "crt0.o"
// NOSTARTFILES: "-lsys_s"

// NODEFAULTLIBS: ld64.lld
// NODEFAULTLIBS: "/nextstep-sdk/usr/lib/crt0.o"
// NODEFAULTLIBS-NOT: "-lsys_s"

// ARCH-MISMATCH: error: unsupported option '-arch' for target 'x86_64-next-nextstep'

// SYSROOT: error: linking for NeXTSTEP requires an explicit SDK sysroot
// SYSROOT-NOT: "/usr/lib/crt0.o"
// SYSROOT-NOT: "-lsys_s"

// GENERIC-MACHO: ld.lld
// GENERIC-MACHO-NOT: ld64.lld

// SDK31: "-internal-externc-isystem" "{{.*}}sdk31/usr/include/ansi"
// SDK31: "-internal-externc-isystem" "{{.*}}sdk31/usr/include/bsd"
// SDK31: "-internal-externc-isystem" "{{.*}}sdk31/usr/include"
// SDK31: "-L{{.*}}sdk31/lib"
// SDK31: "{{.*}}sdk31/lib/crt0.o"
// SDK31: "-lsys_s"

// SDK31-MIXED: "-L{{.*}}sdk31-mixed/lib"
// SDK31-MIXED: "{{.*}}sdk31-mixed/lib/crt0.o"
// SDK31-MIXED: "-lsys_s"

// SDK31-STARTONLY: "-L{{.*}}sdk31-mixed/usr/lib"
// SDK31-STARTONLY: "{{.*}}sdk31-mixed/usr/lib/crt0.o"
// SDK31-STARTONLY-NOT: "-lsys_s"

int main(void) { return 0; }
