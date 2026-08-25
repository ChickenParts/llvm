// RUN: %clang_cc1 -triple ia16-none-elf -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -O2 -emit-llvm -o - %s | FileCheck %s --check-prefix=I486

int byte_lock_free(void) { return __atomic_always_lock_free(1, 0); }
int word_lock_free(void) { return __atomic_always_lock_free(2, 0); }
int dword_lock_free(void) { return __atomic_always_lock_free(4, 0); }

// PRE486-LABEL: define{{.*}} i16 @byte_lock_free
// PRE486: ret i16 0
// PRE486-LABEL: define{{.*}} i16 @word_lock_free
// PRE486: ret i16 0
// PRE486-LABEL: define{{.*}} i16 @dword_lock_free
// PRE486: ret i16 0

// I486-LABEL: define{{.*}} i16 @byte_lock_free
// I486: ret i16 1
// I486-LABEL: define{{.*}} i16 @word_lock_free
// I486: ret i16 1
// I486-LABEL: define{{.*}} i16 @dword_lock_free
// I486: ret i16 0
