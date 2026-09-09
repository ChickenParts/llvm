// REQUIRES: m68k-registered-target
// RUN: env MAC68K_RUNTIME_DIR=%S/../../../llvm/utils/mac68k \
// RUN:   %clang -### --target=m68k-apple-classic %s -o %t.bin \
// RUN:     -Wl,--mac68k-input-resource-source,Resources.r 2>&1 \
// RUN:   | FileCheck %s

// CHECK: "--mac68k-input-resource-source" "Resources.r"

int main(void) { return 0; }
