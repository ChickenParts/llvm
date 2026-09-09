// RUN: %clang_cc1 -triple ia16-none-elf -target-cpu pentium-mmx \
// RUN:   -ffreestanding -emit-llvm -O0 -o - %s | FileCheck %s

#include <mmintrin.h>

// The source-level MMX type stays direct in LLVM IR.  Backend legalization,
// rather than an sret/byval frontend workaround or an MMX-register ABI, splits
// the value into IA-16's established four-word scalar convention.

// CHECK-LABEL: define{{.*}} <1 x i64> @mmx_identity(
// CHECK-SAME: <1 x i64> {{[^)]*}})
// CHECK-NOT: sret
// CHECK-NOT: byval
// CHECK: ret <1 x i64>
__m64 mmx_identity(__m64 value) { return value; }

extern __m64 mmx_external(__m64 value);

// CHECK-LABEL: define{{.*}} <1 x i64> @mmx_forward(
// CHECK-SAME: <1 x i64> {{[^)]*}})
// CHECK-NOT: sret
// CHECK-NOT: byval
// CHECK: call addrspace(1) <1 x i64> @mmx_external(<1 x i64> {{[^)]*}})
// CHECK: ret <1 x i64>
__m64 mmx_forward(__m64 value) { return mmx_external(value); }
