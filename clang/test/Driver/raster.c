// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -std=c23 -c %s 2>&1 | FileCheck --check-prefix=MCXE-C %s
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=/raster/sdk -std=c23 -c %s 2>&1 | FileCheck --check-prefix=POSIX-C %s
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe -mred-zone -c %s 2>&1 | FileCheck --check-prefix=MCXE-REDZONE %s --implicit-check-not='"-disable-red-zone"'
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc -mred-zone -c %s 2>&1 | FileCheck --check-prefix=POSIX-REDZONE %s --implicit-check-not='"-disable-red-zone"'
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe -mred-zone -mno-red-zone -c %s 2>&1 | FileCheck --check-prefix=MCXE-NO-REDZONE %s
// RUN: %clang -### --target=x86_64-unknown-linux-gnu -c %s 2>&1 | FileCheck --check-prefix=HOST-C %s --implicit-check-not='"-disable-red-zone"'
// RUN: %clang --target=x86_64-unknown-raster-mcxe -O1 -fomit-frame-pointer -fno-stack-protector -S -o - %s | FileCheck --check-prefix=RASTER-CODEGEN %s
// RUN: %clang --target=x86_64-unknown-raster-mlibc -O1 -fomit-frame-pointer -fno-stack-protector -S -o - %s | FileCheck --check-prefix=RASTER-CODEGEN %s
// RUN: %clang --target=x86_64-unknown-linux-gnu -mred-zone -O1 -fomit-frame-pointer -fno-stack-protector -S -o - %s | FileCheck --check-prefix=HOST-CODEGEN %s
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -fuse-ld=lld %s 2>&1 | FileCheck --check-prefix=MCXE-LINK %s
// RUN: %clang -### --target=x86_64-unknown-raster-mlibc --sysroot=/raster/sdk -fuse-ld=lld %s 2>&1 | FileCheck --check-prefix=POSIX-LINK %s
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -nostdlib -fuse-ld=lld %s 2>&1 | FileCheck --check-prefix=MCXE-EXPLICIT %s
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -nostartfiles -T server.ld %s 2>&1 | FileCheck --check-prefix=MCXE-NOSTART %s --implicit-check-not=linker_app_x86_64.ld --implicit-check-not=start_app_x86_64.o
// RUN: not %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -pie %s 2>&1 | FileCheck --check-prefix=MCXE-PIE %s
// RUN: not %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -static-pie %s 2>&1 | FileCheck --check-prefix=MCXE-STATIC-PIE %s
// RUN: %clang -### --target=x86_64-unknown-raster-mcxe --sysroot=/raster/sdk -pie -no-pie %s 2>&1 | FileCheck --check-prefix=MCXE-LINK %s --implicit-check-not='"-pie"'
// RUN: not %clang -### --target=x86_64-unknown-raster -c %s 2>&1 | FileCheck --check-prefix=MISSING-ENV %s
// RUN: not %clang -### --target=x86_64-unknown-raster-gnu -c %s 2>&1 | FileCheck --check-prefix=WRONG-ENV %s
// RUN: not %clang -### --target=aarch64-unknown-raster-mlibc -c %s 2>&1 | FileCheck --check-prefix=UNQUALIFIED-ARCH %s
//
// This tests Clang's exact driver actions without an SDK installed.
// Actual MCXE packaging and guest execution are separate Raster CI gates.
//
// MCXE-C: "-cc1"
// MCXE-C-SAME: "-triple" "x86_64-unknown-raster-mcxe"
// MCXE-C: "-disable-red-zone"
// MCXE-C: "-internal-externc-isystem" "/raster/sdk/include"
// MCXE-C-NOT: "/raster/sdk/usr/include"
//
// POSIX-C: "-cc1"
// POSIX-C-SAME: "-triple" "x86_64-unknown-raster-mlibc"
// POSIX-C: "-disable-red-zone"
// POSIX-C: "-internal-externc-isystem" "/raster/sdk/include"
// POSIX-C: "-internal-externc-isystem" "/raster/sdk/usr/include"

// MCXE-REDZONE: "-cc1"
// MCXE-REDZONE-SAME: "-triple" "x86_64-unknown-raster-mcxe"
// POSIX-REDZONE: "-cc1"
// POSIX-REDZONE-SAME: "-triple" "x86_64-unknown-raster-mlibc"
// MCXE-NO-REDZONE: "-disable-red-zone"
// HOST-C: "-cc1"
// HOST-C-SAME: "-triple" "x86_64-unknown-linux-gnu"

// Raster code generation reserves stack space for locals instead of placing
// them below the incoming stack pointer. Ordinary x86_64 keeps its red zone.
// RASTER-CODEGEN-LABEL: raster_red_zone_probe:
// RASTER-CODEGEN: {{(pushq %r[a-z0-9]+|subq \$[0-9]+, %rsp)}}
// RASTER-CODEGEN: movl %edi, {{[0-9]*}}(%rsp)
// RASTER-CODEGEN-NOT: -{{[0-9]+}}(%rsp)
// RASTER-CODEGEN: retq
// HOST-CODEGEN-LABEL: raster_red_zone_probe:
// HOST-CODEGEN: movl %edi, -{{[0-9]+}}(%rsp)
//
// MCXE-LINK: "{{[^"]*}}ld.lld"
// MCXE-LINK: "-m" "elf_x86_64"
// MCXE-LINK: "--no-dynamic-linker"
// MCXE-LINK: "-T" "{{.*}}linker_app_x86_64.ld"
// MCXE-LINK: "{{.*}}start_app_x86_64.o"
// MCXE-LINK: "-lservers_runtime"
// MCXE-LINK: "-lROM"
// MCXE-LINK-NOT: "-lc"
//
// POSIX-LINK: "{{[^"]*}}ld.lld"
// POSIX-LINK: "-m" "elf_x86_64"
// POSIX-LINK: "-dynamic-linker" "/lib/ld.so"
// POSIX-LINK: "{{.*}}crt1.o"
// POSIX-LINK: "-lc"
// POSIX-LINK-NOT: "-lROM"
//
// MCXE-EXPLICIT: "{{[^"]*}}ld.lld"
// MCXE-EXPLICIT: "--no-dynamic-linker"
// MCXE-EXPLICIT-NOT: "start_app_x86_64.o"
// MCXE-EXPLICIT-NOT: "-lservers_runtime"
// MCXE-EXPLICIT-NOT: "-lROM"
// MCXE-EXPLICIT-NOT: "-lc"
//
// MCXE-NOSTART: "{{[^"]*}}ld.lld"
// MCXE-NOSTART-SAME: "-T" "server.ld"
// MCXE-NOSTART-SAME: "-lservers_runtime" "-lROM"
// MCXE-PIE: error: unsupported option '-pie' for target 'x86_64-unknown-raster-mcxe'
// MCXE-STATIC-PIE: error: unsupported option '-static-pie' for target 'x86_64-unknown-raster-mcxe'
//
// MISSING-ENV: error: unsupported argument 'x86_64-unknown-raster' to option '-target'
// WRONG-ENV: error: unsupported argument 'x86_64-unknown-raster-gnu' to option '-target'
// UNQUALIFIED-ARCH: error: unsupported option 'Raster toolchain' for target 'aarch64-unknown-raster-mlibc'

__attribute__((noinline)) int raster_red_zone_probe(int value) {
  volatile int slot = value;
  return slot;
}

int main(void) { return 23; }

// UNSUPPORTED: system-windows
// REQUIRES: x86-registered-target
//
