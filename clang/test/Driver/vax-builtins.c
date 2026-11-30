// RUN: %clang -print-libgcc-file-name --target=vax-unknown-none-elf --rtlib=compiler-rt | FileCheck %s --check-prefix=QUERY
// RUN: %clang -### --target=vax-unknown-none-elf --rtlib=compiler-rt -fuse-ld=lld -o %t %s 2>&1 | FileCheck %s --check-prefix=LINK

// QUERY: libclang_rt.builtins{{(-vax)?}}.a

// LINK: {{".*ld.lld.*"}} "-m" "elf32vax"
// LINK: libclang_rt.builtins{{(-vax)?}}.a
// LINK-NOT: -lgcc

int main(void) { return 0; }
