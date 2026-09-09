// Test that all ia16 triple variants are accepted and produce correct CPU selection.

// RUN: %clang -target ia16-none-elf -### %s 2>&1 | FileCheck --check-prefix=IA16 %s
// RUN: %clang -target i8086-none-elf -### %s 2>&1 | FileCheck --check-prefix=I8086 %s
// RUN: %clang -target i80186-none-elf -### %s 2>&1 | FileCheck --check-prefix=I80186 %s
// RUN: %clang -target i80286-none-elf -### %s 2>&1 | FileCheck --check-prefix=I80286 %s
// RUN: %clang -target v20-none-elf -### %s 2>&1 | FileCheck --check-prefix=V20 %s
// RUN: %clang -target v30-none-elf -### %s 2>&1 | FileCheck --check-prefix=V30 %s

// IA16: "-target-cpu" "8086"
// IA16: "-m" "elf_ia16"
// I8086: "-target-cpu" "8086"
// I80186: "-target-cpu" "80186"
// I80286: "-target-cpu" "80286"
// V20: "-target-cpu" "v20"
// V30: "-target-cpu" "v30"
