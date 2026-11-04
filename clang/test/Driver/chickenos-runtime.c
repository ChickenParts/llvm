// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static-libstdc++ %s 2>&1 | FileCheck %s --check-prefix=STATIC-CXX
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static -static-libstdc++ %s 2>&1 | FileCheck %s --check-prefix=FULL-STATIC
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static-pie -static-libstdc++ %s 2>&1 | FileCheck %s --check-prefix=FULL-STATIC
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static-libstdc++ -nostdlib %s 2>&1 | FileCheck %s --check-prefix=NO-CXX
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static-libstdc++ -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=NO-CXX
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --driver-mode=g++ -static-libstdc++ -r %s 2>&1 | FileCheck %s --check-prefix=NO-CXX
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc -fprofile-instr-generate %s 2>&1 | FileCheck %s --check-prefix=PROFILE
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc --coverage %s 2>&1 | FileCheck %s --check-prefix=PROFILE
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc -fprofile-instr-generate -noprofilelib %s 2>&1 | FileCheck %s --check-prefix=NO-PROFILE
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc -fprofile-instr-generate -nostdlib %s 2>&1 | FileCheck %s --check-prefix=SUPPRESSED
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc -fprofile-instr-generate -nodefaultlibs %s 2>&1 | FileCheck %s --check-prefix=SUPPRESSED
// RUN: %clang -### --target=x86_64-unknown-chickenos-mlibc -fprofile-instr-generate -r %s 2>&1 | FileCheck %s --check-prefix=SUPPRESSED
//
// STATIC-CXX-NOT: warning: argument unused
// STATIC-CXX: "-Bstatic" "-lc++" "-Bdynamic" "-lc"
// FULL-STATIC-NOT: warning: argument unused
// FULL-STATIC: "-static"
// FULL-STATIC-NOT: "-Bstatic"
// FULL-STATIC: "-lc++" "-lc"
// NO-CXX: "{{[^"]*}}ld.lld"
// NO-CXX-NOT: "-Bstatic"
// NO-CXX-NOT: "-lc++"
//
// PROFILE: "{{[^"]*}}ld.lld"
// PROFILE-SAME: "{{[^"]*}}libclang_rt.profile{{[^"/]*}}.a" "-lc"
// NO-PROFILE: "{{[^"]*}}ld.lld"
// NO-PROFILE-NOT: libclang_rt.profile
// NO-PROFILE: "-lc"
// SUPPRESSED: "{{[^"]*}}ld.lld"
// SUPPRESSED-SAME: "{{[^"]*}}libclang_rt.profile{{[^"/]*}}.a"
// SUPPRESSED-NOT: "-lc"
