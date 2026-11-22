// REQUIRES: x86-registered-target
// RUN: %clang --target=i586-pc-msdosdjgpp -march=i386 -std=c17 -S -emit-llvm %s -o - | FileCheck %s
// RUN: %clang --target=i386-pc-msdosdjgpp -march=i386 -std=c17 -c %s -o %t
// RUN: llvm-readobj --file-headers --sections --symbols %t | FileCheck %s --check-prefix=COFF
// RUN: not %clang --target=i386-pc-msdosdjgpp -march=i386 -### %s 2>&1 | FileCheck %s --check-prefix=LINK

#if !defined(__MSDOS__) || !defined(__GO32__) || __DJGPP__ != 2
#error missing DJGPP target macros
#endif
#if defined(_WIN32) || defined(__unix__)
#error unexpected host target macro
#endif

_Static_assert(sizeof(void *) == 4 && sizeof(long) == 4, "ILP32");
_Static_assert(sizeof(long double) == 12, "x87 storage");
_Static_assert(_Alignof(double) == 4, "double alignment");
_Static_assert(__builtin_types_compatible_p(__SIZE_TYPE__, unsigned long), "size_t");
_Static_assert(__builtin_types_compatible_p(__PTRDIFF_TYPE__, int), "ptrdiff_t");
_Static_assert(__builtin_types_compatible_p(__WCHAR_TYPE__, unsigned short), "wchar_t");
_Static_assert(__builtin_types_compatible_p(__WINT_TYPE__, int), "wint_t");

// CHECK: target datalayout = "e-m:x-
// CHECK: define{{.*}} i32 @dos32_entry(
// COFF: Format: COFF-i386
// COFF: Name: .rodata
// COFF-NOT: Name: .llvm_addrsig
// COFF: Name: _dos32_entry
// LINK: linking DJGPP executables (use the DJGPP reference linker)
int dos32_entry(int x) { return x + 1; }

const char dos32_banner[] = "go32";
