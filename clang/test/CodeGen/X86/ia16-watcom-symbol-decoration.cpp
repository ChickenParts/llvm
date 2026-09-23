// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s --check-prefix=PROFILE
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm -o - %s | FileCheck %s --check-prefix=NO-PROFILE

int cpp_data = 1;
int ordinary_cpp(int value) { return value + cpp_data; }
int __watcall watcall_cpp(int value) { return value + 1; }

extern "C" {
int c_data = 2;
int __watcall c_watcall(int value) { return value + c_data; }
}

// C++-linkage names stay Itanium-mangled. C-linkage names use the measured
// Watcom data and explicit-WatCall decorations under the profile.
// PROFILE-DAG: @cpp_data = global i16 1
// PROFILE-DAG: define{{.*}} @_Z12ordinary_cppi{{[(]}}
// PROFILE-DAG: define{{.*}} x86_watcallcc{{.*}} @_Z11watcall_cppi{{[(]}}
// PROFILE-DAG: @_c_data = global i16 2
// PROFILE-DAG: define{{.*}} x86_watcallcc{{.*}} @c_watcall_{{[(]}}

// With the profile disabled, the C++ names remain identical and the C-linkage
// names use Clang's ordinary spelling.
// NO-PROFILE-DAG: @cpp_data = global i16 1
// NO-PROFILE-DAG: define{{.*}} @_Z12ordinary_cppi{{[(]}}
// NO-PROFILE-DAG: define{{.*}} x86_watcallcc{{.*}} @_Z11watcall_cppi{{[(]}}
// NO-PROFILE-DAG: @c_data = global i16 2
// NO-PROFILE-DAG: define{{.*}} x86_watcallcc{{.*}} @c_watcall{{[(]}}
