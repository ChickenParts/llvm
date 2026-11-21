// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=tiny -fdefault-calling-conv=watcall -emit-llvm -o - %s | FileCheck %s --check-prefix=WATCALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=small -fdefault-calling-conv=watcall -emit-llvm -o - %s | FileCheck %s --check-prefix=WATCALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=medium -fdefault-calling-conv=watcall -emit-llvm -o - %s | FileCheck %s --check-prefix=WATCALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=compact -fdefault-calling-conv=watcall -emit-llvm -o - %s | FileCheck %s --check-prefix=WATCALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -mmemory-model=large -fdefault-calling-conv=watcall -emit-llvm -o - %s | FileCheck %s --check-prefix=WATCALL
// RUN: %clang_cc1 -triple ia16-pc-msdos -fdefault-calling-conv=stdcall -emit-llvm -o - %s | FileCheck %s --check-prefix=STDCALL
// RUN: %clang --target=ia16-pc-msdos -mrtd -S -emit-llvm -o - %s | FileCheck %s --check-prefix=STDCALL

int external(int, int);
int ordinary(int a, int b) { return external(a, b); }
int variadic(int fixed, ...);
int call_variadic(int value) { return variadic(1, value); }

// WATCALL: define {{.*}}x86_watcallcc i16 @ordinary(
// WATCALL: call x86_watcallcc {{.*}}i16 @external(
// A variadic function falls back to the target's C convention.
// WATCALL: call addrspace(1) i16 (i16, ...) @variadic(
// WATCALL: declare i16 @variadic(

// STDCALL: define {{.*}}x86_stdcall16cc i16 @ordinary(
// STDCALL: call x86_stdcall16cc {{.*}}i16 @external(
