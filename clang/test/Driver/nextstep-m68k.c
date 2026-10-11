// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk %s 2>&1 | FileCheck %s --check-prefix=LINK --implicit-check-not=-platform_version --implicit-check-not=-macos_version_min --implicit-check-not=-dynamic --implicit-check-not=-lSystem --implicit-check-not='"/usr/lib/' --implicit-check-not='"-L/usr/lib/'
// RUN: mkdir -p %t/runtime/lib/m68k-next-nextstep
// RUN: touch %t/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -resource-dir=%t/runtime %s 2>&1 | FileCheck %s --check-prefix=RUNTIME-LINK
// RUN: %clang --target=m68k-next-nextstep3.1 --rtlib=compiler-rt -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=CANONICAL-QUERY
// RUN: %clang --target=m68k-unknown-nextstep --rtlib=compiler-rt -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=CANONICAL-QUERY
// RUN: %clang -### --target=m68k-next-nextstep3.1 -fuse-ld=lld --sysroot=/nextstep-sdk -resource-dir=%t/runtime %s 2>&1 | FileCheck %s --check-prefix=CANONICAL-LINK
// RUN: %clang -### --target=m68k-unknown-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -resource-dir=%t/runtime %s 2>&1 | FileCheck %s --check-prefix=CANONICAL-LINK
// RUN: mkdir -p %t/runtime-priority/lib/m68k-next-nextstep3.1 %t/runtime-priority/lib/m68k-next-nextstep
// RUN: touch %t/runtime-priority/lib/m68k-next-nextstep3.1/libclang_rt.builtins.a %t/runtime-priority/lib/m68k-next-nextstep/libclang_rt.builtins.a
// RUN: %clang --target=m68k-next-nextstep3.1 --rtlib=compiler-rt -resource-dir=%t/runtime-priority -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RT-PRIORITY
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -Wl,-e,wrapped_entry -e explicit_entry %s 2>&1 | FileCheck %s --check-prefix=ENTRY
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -Xlinker -map -Xlinker %t/nextstep-map-xlinker.map %s 2>&1 | FileCheck %s --check-prefix=MAP-X
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -Wl,-map,%t/nextstep-map-wl.map %s 2>&1 | FileCheck %s --check-prefix=MAP-WL
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -c %s 2>&1 | FileCheck %s --check-prefix=COMPILE
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -mcpu=68030 -c %s 2>&1 | FileCheck %s --check-prefix=MC68030
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -S %s 2>&1 | FileCheck %s --check-prefix=ASSEMBLY
// RUN: %clang -### --target=m68k-next-nextstep --sysroot=/nextstep-sdk -E %s 2>&1 | FileCheck %s --check-prefix=PREPROCESS
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -nostdlib %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -resource-dir=%t/runtime -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=NOSTARTFILES
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=NODEFAULTLIBS
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -resource-dir=%t/runtime -nolibc %s 2>&1 | FileCheck %s --check-prefix=NOLIBC
// RUN: mkdir -p %t/sdk-profile/usr/lib %t/sdk-profile/lib
// RUN: touch %t/sdk-profile/usr/lib/gcrt0.o %t/sdk-profile/usr/lib/libsys_p.a %t/sdk-profile/lib/crt0.o %t/sdk-profile/lib/libsys_s.a
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk-profile -resource-dir=%t/runtime -pg %s 2>&1 | FileCheck %s --check-prefix=PROFILE-LINK
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk-profile -resource-dir=%t/runtime -pg -nostartfiles %s 2>&1 | FileCheck %s --check-prefix=PROFILE-NOSTART
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk-profile -resource-dir=%t/runtime -pg -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=PROFILE-NODEFAULTS
// RUN: %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk-profile -resource-dir=%t/runtime -pg -nostdlib %s 2>&1 | FileCheck %s --check-prefix=PROFILE-NOSTDLIB
// RUN: mkdir -p %t/sdk-no-profile/usr/lib
// RUN: touch %t/sdk-no-profile/usr/lib/crt0.o %t/sdk-no-profile/usr/lib/libsys_s.a
// RUN: not %clang --target=m68k-next-nextstep -fuse-ld=lld --sysroot=%t/sdk-no-profile -resource-dir=%t/runtime -pg %s -o %t/no-profile.out 2>&1 | FileCheck %s --check-prefix=PROFILE-MISSING
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -p %s 2>&1 | FileCheck %s --check-prefix=PFLAG
// RUN: %clang --target=m68k-next-nextstep -pg -O0 -S %s -o - 2>&1 | FileCheck %s --check-prefix=PROFILE-O0
// RUN: %clang --target=m68k-next-nextstep -pg -O1 -S %s -o - 2>&1 | FileCheck %s --check-prefix=PROFILE-O1
// RUN: %clang --target=m68k-unknown-unknown-macho -pg -O0 -S %s -o - 2>&1 | FileCheck %s --check-prefix=GENERIC-MACHO-PG
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: %clang --target=m68k-next-nextstep --rtlib=platform -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -mcpu=68020 -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY-68020
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -mcpu=68030 -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -mcpu=68040 -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -mabi=gnu -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: %clang --target=m68k-next-nextstep --rtlib=compiler-rt -mno-align-int -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTQUERY
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk --rtlib=libgcc %s 2>&1 | FileCheck %s --check-prefix=RTLIBGCC
// RUN: not %clang --target=m68k-next-nextstep --rtlib=invalid -resource-dir=%t/runtime -print-libgcc-file-name 2>&1 | FileCheck %s --check-prefix=RTINVALID
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -mcpu=68000 %s 2>&1 | FileCheck %s --check-prefix=RTCPU
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -malign-int %s 2>&1 | FileCheck %s --check-prefix=RTABI
// RUN: not %clang -### --target=m68k-next-nextstep -fuse-ld=lld --sysroot=/nextstep-sdk -mabi=align-int %s 2>&1 | FileCheck %s --check-prefix=RTABI
// RUN: %clang -### --target=m68k-next-nextstep -nostdlib -mcpu=68000 %s 2>&1 | FileCheck %s --check-prefix=NOSTDLIB-68000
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
// RUNTIME-LINK: "{{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a"
// RUNTIME-LINK-SAME: "-lsys_s"
// CANONICAL-QUERY: {{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a
// CANONICAL-LINK: "{{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a"
// CANONICAL-LINK-SAME: "-lsys_s"
// RT-PRIORITY: {{.*}}/runtime-priority/lib/m68k-next-nextstep3.1/libclang_rt.builtins.a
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

// MAP-X: ld64.lld
// MAP-X-NOT: -Xlinker
// MAP-X-NOT: -Wl,
// MAP-X-SAME: "-map" "{{.*}}nextstep-map-xlinker.map"
// MAP-X-NOT: "-map"
// MAP-X-NOT: -Xlinker
// MAP-X-NOT: -Wl,

// MAP-WL: ld64.lld
// MAP-WL-NOT: -Xlinker
// MAP-WL-NOT: -Wl,
// MAP-WL-SAME: "-map" "{{.*}}nextstep-map-wl.map"
// MAP-WL-NOT: "-map"
// MAP-WL-NOT: -Xlinker
// MAP-WL-NOT: -Wl,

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
// NOSTDLIB-NOT: "libclang_rt.builtins"

// NOSTARTFILES: ld64.lld
// NOSTARTFILES-NOT: "crt0.o"
// NOSTARTFILES: "{{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a"
// NOSTARTFILES: "-lsys_s"

// NODEFAULTLIBS: ld64.lld
// NODEFAULTLIBS: "/nextstep-sdk/usr/lib/crt0.o"
// NODEFAULTLIBS-NOT: "-lsys_s"
// NODEFAULTLIBS-NOT: "libclang_rt.builtins"

// NOLIBC: ld64.lld
// NOLIBC: "{{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a"
// NOLIBC-NOT: "-lsys_s"

// PROFILE-LINK: "-cc1"
// PROFILE-LINK-SAME: "-pg"
// PROFILE-LINK: ld64.lld
// PROFILE-LINK-SAME: "-L{{.*}}sdk-profile/usr/lib"
// PROFILE-LINK-NOT: "/crt0.o"
// PROFILE-LINK-SAME: "{{.*}}sdk-profile/usr/lib/gcrt0.o"
// PROFILE-LINK-SAME: "-e" "start"
// PROFILE-LINK-SAME: "{{.*}}libclang_rt.builtins.a"
// PROFILE-LINK-SAME: "-lsys_p"
// PROFILE-LINK-NOT: "-lsys_s"
// PROFILE-NOSTART: ld64.lld
// PROFILE-NOSTART-NOT: "gcrt0.o"
// PROFILE-NOSTART-SAME: "-lsys_p"
// PROFILE-NOSTART-NOT: "-lsys_s"
// PROFILE-NODEFAULTS: ld64.lld
// PROFILE-NODEFAULTS-SAME: "{{.*}}sdk-profile/usr/lib/gcrt0.o"
// PROFILE-NODEFAULTS-NOT: "-lsys_p"
// PROFILE-NODEFAULTS-NOT: "-lsys_s"
// PROFILE-NOSTDLIB: "-cc1"
// PROFILE-NOSTDLIB-SAME: "-pg"
// PROFILE-NOSTDLIB: ld64.lld
// PROFILE-NOSTDLIB-NOT: "gcrt0.o"
// PROFILE-NOSTDLIB-NOT: "-lsys_p"
// PROFILE-MISSING: gcrt0.o
// PROFILE-MISSING: library not found for -lsys_p
// PFLAG: error: unsupported option '-p' for target 'm68k-next-nextstep'
// PROFILE-O0-LABEL: _main:
// PROFILE-O0: link.w %a6
// PROFILE-O0: jsr mcount
// PROFILE-O0-NOT: jsr _mcount
// PROFILE-O1-LABEL: _main:
// PROFILE-O1: link.w %a6
// PROFILE-O1: jsr mcount
// PROFILE-O1-NOT: jsr _mcount
// GENERIC-MACHO-PG-LABEL: _main:
// GENERIC-MACHO-PG-NOT: jsr mcount
// GENERIC-MACHO-PG-NOT: jsr _mcount

// RTQUERY: {{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a
// RTQUERY-68020: {{.*}}/runtime/lib/m68k-next-nextstep/libclang_rt.builtins.a
// RTLIBGCC: error: unsupported runtime library 'libgcc' for platform 'NeXTSTEP'
// RTLIBGCC-NOT: "-lgcc"
// RTINVALID: error: invalid runtime library name in argument '--rtlib=invalid'
// RTCPU: error: compiler-rt for NeXTSTEP requires an M68020-or-later CPU (got 'M68000')
// RTABI: error: compiler-rt for NeXTSTEP does not support the M68k 'align-int' ABI
// NOSTDLIB-68000: ld64.lld
// NOSTDLIB-68000-NOT: error:
// NOSTDLIB-68000-NOT: "libclang_rt.builtins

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
