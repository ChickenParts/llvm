// RUN: %clang -### --target=i386-pc-windows-msvc -fmsvc2-eh -fno-exceptions -c %s 2>&1 | FileCheck %s --check-prefix=NO-EH
// RUN: %clang -### --target=i686-pc-windows-msvc -fmsvc2-eh -fcxx-exceptions -c %s 2>&1 | FileCheck %s --check-prefix=EH
// RUN: not %clang -### --target=x86_64-pc-windows-msvc -fmsvc2-eh -c %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
// RUN: not %clang -### --target=i686-w64-windows-gnu -fmsvc2-eh -c %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
// RUN: not %clang -### --target=i686-unknown-linux-gnu -fmsvc2-eh -c %s 2>&1 | FileCheck %s --check-prefix=BAD-TARGET
// RUN: not %clang -### --target=i686-pc-windows-msvc -x c -fmsvc2-eh -c %s 2>&1 | FileCheck %s --check-prefix=BAD-LANGUAGE
// RUN: not %clang -### --target=i686-pc-windows-msvc -fmsvc2-eh -frtti -c %s 2>&1 | FileCheck %s --check-prefix=BAD-RTTI
// RUN: not %clang_cc1 -triple i686-unknown-linux-gnu -x c++ -fmsvc2-eh -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CC1-BAD-TARGET
// RUN: not %clang_cc1 -triple i686-pc-windows-msvc -x c -fmsvc2-eh -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CC1-BAD-LANGUAGE
// RUN: not %clang_cc1 -triple i686-pc-windows-msvc -x c++ -fmsvc2-eh -frtti -fsyntax-only %s 2>&1 | FileCheck %s --check-prefix=CC1-BAD-RTTI

// NO-EH-DAG: "-fmsvc2-eh"
// NO-EH-DAG: "-fno-rtti"
// NO-EH-NOT: "-fcxx-exceptions"
// NO-EH-NOT: "-fexceptions"

// EH: "-fmsvc2-eh"
// EH: "-fcxx-exceptions"
// EH: "-fexceptions"

// BAD-TARGET: error: unsupported option '-fmsvc2-eh' for target
// BAD-LANGUAGE: error: unsupported option '-fmsvc2-eh' for language mode
// BAD-RTTI: error: invalid argument '-fmsvc2-eh' not allowed with '-frtti'

// CC1-BAD-TARGET: error: unsupported option '-fmsvc2-eh' for target
// CC1-BAD-LANGUAGE: error: unsupported option '-fmsvc2-eh' for language mode
// CC1-BAD-RTTI: error: invalid argument '-fmsvc2-eh' not allowed with '-frtti'

void msvc2_eh_driver_input();
