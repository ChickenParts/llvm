// RUN: %clang_cc1 -triple ia16-none-elf -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 8086 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v20 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu v30 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80186 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80286 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80386 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i386 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=PRE486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80486 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i486 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu 80586 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu i586 -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486
// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium_mmx -emit-llvm -o - %s \
// RUN:   | FileCheck %s --check-prefix=I486

_Bool byte_lock_free(void) { return __atomic_always_lock_free(1, 0); }
_Bool word_lock_free(void) { return __atomic_always_lock_free(2, 0); }
_Bool dword_lock_free(void) { return __atomic_always_lock_free(4, 0); }

// PRE486-LABEL: define{{.*}}i1 @byte_lock_free()
// PRE486: ret i1 false
// PRE486-LABEL: define{{.*}}i1 @word_lock_free()
// PRE486: ret i1 false
// PRE486-LABEL: define{{.*}}i1 @dword_lock_free()
// PRE486: ret i1 false

// I486-LABEL: define{{.*}}i1 @byte_lock_free()
// I486: ret i1 true
// I486-LABEL: define{{.*}}i1 @word_lock_free()
// I486: ret i1 true
// I486-LABEL: define{{.*}}i1 @dword_lock_free()
// I486: ret i1 false
