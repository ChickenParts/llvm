// RUN: %clang -print-libgcc-file-name --target=vax-unknown-none-elf --rtlib=compiler-rt | FileCheck %s --check-prefix=QUERY
// RUN: %clang -### --target=vax-unknown-none-elf --rtlib=compiler-rt -fuse-ld=lld -o %t %s 2>&1 | FileCheck %s --check-prefix=LINK
// RUN: rm -rf %t.resource && mkdir -p %t.resource/lib/vax-unknown-none-elf
// RUN: touch %t.resource/lib/vax-unknown-none-elf/libclang_rt.builtins.a
// RUN: %clang --target=vax-unknown-chickenos -resource-dir %t.resource -print-libgcc-file-name | FileCheck %s --check-prefix=SHARED
// RUN: %clang --target=vax-unknown-chickenos-mlibc -resource-dir %t.resource -print-libgcc-file-name | FileCheck %s --check-prefix=SHARED
// RUN: %clang -### --target=vax-unknown-chickenos -resource-dir %t.resource -static -nostartfiles -nolibc -o %t %s 2>&1 | FileCheck %s --check-prefix=CHICKENOS
// RUN: mkdir -p %t.resource/lib/vax-unknown-chickenos
// RUN: touch %t.resource/lib/vax-unknown-chickenos/libclang_rt.builtins.a
// RUN: %clang --target=vax-unknown-chickenos -resource-dir %t.resource -print-libgcc-file-name | FileCheck %s --check-prefix=SPECIFIC

// QUERY: libclang_rt.builtins{{(-vax)?}}.a

// LINK: {{".*ld.lld.*"}} "-m" "elf32vax"
// LINK: libclang_rt.builtins{{(-vax)?}}.a
// LINK-NOT: -lgcc
// SHARED: lib{{[/\\]}}vax-unknown-none-elf{{[/\\]}}libclang_rt.builtins.a
// CHICKENOS: "-m" "elf32vax_chickenos"
// CHICKENOS: lib{{[/\\]}}vax-unknown-none-elf{{[/\\]}}libclang_rt.builtins.a
// CHICKENOS-NOT: -lgcc
// SPECIFIC: lib{{[/\\]}}vax-unknown-chickenos{{[/\\]}}libclang_rt.builtins.a

int main(void) { return 0; }
