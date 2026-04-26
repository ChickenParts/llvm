// Verify clang routes __pascal and __stdcall to the IA-16 backend's
// Pascal16 / StdCall16 lowerings instead of silently mapping to cdecl
// (Pascal) or x86_stdcallcc (StdCall, which has no IA-16 dispatch).

// REQUIRES: x86-registered-target

// IR check: we must emit the 16-bit-specific calling-conv markers.
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm %s -o - \
// RUN:   | FileCheck --check-prefix=IR %s

// IR: define{{.*}} x86_pascal16cc {{.*}} @pas3
int __pascal pas3(int a, int b, int c) { return a + b + c; }

// IR: define{{.*}} x86_stdcall16cc {{.*}} @std2
int __stdcall std2(int a, int b) { return a + b; }

// Plain cdecl must remain CC_C (no marker — uses backend default for ia16).
// IR: define {{.*}} @cd2
int cd2(int a, int b) { return a + b; }

// Codegen check: pascal pushes L-to-R (first arg at highest offset) and
// callee cleans up via retw $N; stdcall pushes R-to-L like cdecl but
// also callee-cleans.
// RUN: %clang --target=ia16-pc-msdos -S -O1 %s -o - \
// RUN:   | FileCheck --check-prefix=ASM %s

// ASM: pas3:
// ASM: retw	$6

// ASM: std2:
// ASM: retw	$4

// ASM: cd2:
// cdecl must NOT emit an immediate after retw (caller cleans).
// ASM: retw{{[[:space:]]*$}}
