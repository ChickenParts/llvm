// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -dM -E %s | FileCheck --check-prefix=TINY %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -dM -E %s | FileCheck --check-prefix=SMALL %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -dM -E %s | FileCheck --check-prefix=MEDIUM %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -dM -E %s | FileCheck --check-prefix=COMPACT %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -dM -E %s | FileCheck --check-prefix=LARGE %s
// RUN: %clang -target ia16-unknown-elf -dM -E %s | FileCheck --check-prefix=DEFAULT %s
// RUN: not %clang -target ia16-unknown-elf -mmemory-model=huge -fsyntax-only %s \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-HUGE %s
// RUN: not %clang -target ia16-unknown-elf -mmemory-model=bogus -S -emit-llvm %s -o - \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=huge -fsyntax-only %s \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-HUGE %s
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=bogus -emit-llvm %s -o - \
// RUN:   2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=bogus -mmemory-model=small \
// RUN:   -fsyntax-only %s
// RUN: %clang_cc1 -triple ia16-unknown-elf -mmemory-model=bogus -mmemory-model=large \
// RUN:   -fsyntax-only %s
// RUN: not %clang -target ia16-unknown-elf -mmemory-model=large -mmemory-model=bogus \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s
// RUN: not %clang_cc1 -triple ia16-unknown-elf -mmemory-model=small -mmemory-model=bogus \
// RUN:   -fsyntax-only %s 2>&1 | FileCheck --check-prefix=INVALID-BOGUS %s

// Verify the frontend continues to emit the selected ABI metadata for every
// supported model.
// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -S -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=ABI-TINY %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -S -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=ABI-SMALL %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -S -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=ABI-MEDIUM %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -S -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=ABI-COMPACT %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -S -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=ABI-LARGE %s

// Verify default pointer sizes per memory model.
// RUN: %clang -target ia16-unknown-elf -mmemory-model=tiny -fsyntax-only -DCHECK_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=small -fsyntax-only -DCHECK_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=medium -fsyntax-only -DCHECK_PTR_SIZE=2 -DCHECK_CODE_PTR_SIZE=4 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=compact -fsyntax-only -DCHECK_PTR_SIZE=4 -DCHECK_CODE_PTR_SIZE=2 %s
// RUN: %clang -target ia16-unknown-elf -mmemory-model=large -fsyntax-only -DCHECK_PTR_SIZE=4 -DCHECK_CODE_PTR_SIZE=4 %s

#ifdef CHECK_PTR_SIZE
_Static_assert(sizeof(void (*)(void)) == CHECK_CODE_PTR_SIZE, "wrong code pointer size");
_Static_assert(_Alignof(void (*)(void)) == 2, "code pointers must be word-aligned");
_Static_assert(sizeof(void *) == CHECK_PTR_SIZE, "wrong default pointer size");
_Static_assert(_Alignof(void *) == 2, "default pointers must be word-aligned");
_Static_assert(sizeof(void __far *) == 4, "wrong far pointer size");
_Static_assert(_Alignof(void __far *) == 2, "far pointers must be word-aligned");
_Static_assert(sizeof(void __huge *) == 4, "wrong huge pointer size");
_Static_assert(_Alignof(void __huge *) == 2, "huge pointers must be word-aligned");
#endif

int ia16_memory_model_metadata(void) { return 0; }

// TINY: #define __NEAR_CODE__ 1
// TINY: #define __NEAR_DATA__ 1
// TINY: #define __TINY__ 1
// TINY-NOT: #define __SMALL__
// TINY-NOT: #define __FAR_CODE__
// TINY-NOT: #define __FAR_DATA__

// SMALL: #define __NEAR_CODE__ 1
// SMALL: #define __NEAR_DATA__ 1
// SMALL: #define __SMALL__ 1
// SMALL-NOT: #define __TINY__
// SMALL-NOT: #define __FAR_CODE__
// SMALL-NOT: #define __FAR_DATA__

// MEDIUM: #define __FAR_CODE__ 1
// MEDIUM: #define __MEDIUM__ 1
// MEDIUM: #define __NEAR_DATA__ 1
// MEDIUM-NOT: #define __NEAR_CODE__
// MEDIUM-NOT: #define __FAR_DATA__

// COMPACT: #define __COMPACT__ 1
// COMPACT: #define __FAR_DATA__ 1
// COMPACT: #define __NEAR_CODE__ 1
// COMPACT-NOT: #define __NEAR_DATA__
// COMPACT-NOT: #define __FAR_CODE__

// LARGE: #define __FAR_CODE__ 1
// LARGE: #define __FAR_DATA__ 1
// LARGE: #define __LARGE__ 1
// LARGE-NOT: #define __NEAR_CODE__
// LARGE-NOT: #define __NEAR_DATA__

// Default should be small model
// DEFAULT: #define __NEAR_CODE__ 1
// DEFAULT: #define __NEAR_DATA__ 1
// DEFAULT: #define __SMALL__ 1

// INVALID-HUGE: error: invalid value 'huge' in '-mmemory-model=huge', expected one of: tiny, small, medium, compact, large
// INVALID-BOGUS: error: invalid value 'bogus' in '-mmemory-model=bogus', expected one of: tiny, small, medium, compact, large

// ABI-TINY: !{i32 1, !"target-abi", !"tiny"}
// ABI-SMALL: !{i32 1, !"target-abi", !"small"}
// ABI-MEDIUM: !{i32 1, !"target-abi", !"medium"}
// ABI-COMPACT: !{i32 1, !"target-abi", !"compact"}
// ABI-LARGE: !{i32 1, !"target-abi", !"large"}
