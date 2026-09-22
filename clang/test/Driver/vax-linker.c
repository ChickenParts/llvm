// RUN: %clang -### -target vax-none-elf -fuse-ld=lld -o %t.out %s 2>&1 | FileCheck --check-prefix=VAX %s
// VAX-NOT: gcc
// VAX: {{".*ld.lld.*"}} "-m" "elf32vax"
// VAX-NOT: gcc

int main() { return 0; }
