// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s --check-prefix=IA16
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm -o - %s | FileCheck %s --check-prefix=NO-PROFILE
// RUN: %clang_cc1 -triple=i386-pc-linux-gnu -fwatcom-compat -DOMIT_WATCOM_PRAGMA -emit-llvm -o - %s | FileCheck %s --check-prefix=NONIA16

extern int external_data;
int defined_data = 7;
static int static_data = 9;

extern int __watcall external_watcall(int);
int __watcall defined_watcall(int value) { return value + external_data; }

int __watcall redeclared_watcall(int);
int redeclared_watcall(int value) { return value; }

static int __watcall static_watcall(int value) { return value + static_data; }

#ifndef OMIT_WATCOM_PRAGMA
#pragma aux pragma_alias "exact_pragma_symbol" parm [bx]
#pragma aux pragma_no_alias parm [bx]
#endif
int __watcall pragma_alias(int);
int __watcall pragma_no_alias(int);
extern int __watcall asm_alias(int) __asm__("exact_asm_symbol");
extern int asm_data __asm__("exact_asm_data");

int plain_function(int value) { return value; }

int use_symbols(int value) {
  return external_watcall(value) + defined_watcall(value) +
         redeclared_watcall(value) + static_watcall(value) +
         pragma_alias(value) + pragma_no_alias(value) + asm_alias(value) +
         external_data + defined_data +
         static_data + asm_data;
}

// IA16-DAG: @_external_data = external global i16
// IA16-DAG: @_defined_data = global i16 7
// IA16-DAG: @_static_data = internal global i16 9
// IA16-DAG: declare{{.*}} x86_watcallcc {{.*}} @external_watcall_{{[(]}}
// IA16-DAG: define{{.*}} x86_watcallcc {{.*}} @defined_watcall_{{[(]}}
// IA16-DAG: define{{.*}} x86_watcallcc {{.*}} @redeclared_watcall_{{[(]}}
// IA16-DAG: define internal x86_watcallcc {{.*}} @static_watcall_{{[(]}}
// IA16-DAG: @exact_pragma_symbol
// IA16-DAG: declare{{.*}} x86_watcallcc {{.*}} @pragma_no_alias_{{[(]}}
// IA16-DAG: @exact_asm_symbol
// IA16-DAG: @exact_asm_data
// IA16-DAG: define{{.*}} @plain_function{{[(]}}

// The opt-in spelling rule does not affect unprofiled IA16 output.
// NO-PROFILE-DAG: @external_data = external global i16
// NO-PROFILE-DAG: @defined_data = global i16 7
// NO-PROFILE-DAG: @static_data = internal global i16 9
// NO-PROFILE-DAG: declare{{.*}} x86_watcallcc {{.*}} @external_watcall{{[(]}}
// NO-PROFILE-DAG: define{{.*}} x86_watcallcc {{.*}} @defined_watcall{{[(]}}
// NO-PROFILE-DAG: define{{.*}} x86_watcallcc {{.*}} @redeclared_watcall{{[(]}}
// NO-PROFILE-DAG: define{{.*}} @plain_function{{[(]}}

// The driver rejects the profile for non-IA16 targets; the cc1 guard also
// keeps names unchanged if the language option is supplied directly.
// NONIA16-DAG: @external_data = external global i32
// NONIA16-DAG: @defined_data = global i32 7
// NONIA16-DAG: @static_data = internal global i32 9
// NONIA16-DAG: declare{{.*}} x86_watcallcc {{.*}} @external_watcall{{[(]}}
// NONIA16-DAG: define{{.*}} x86_watcallcc {{.*}} @defined_watcall{{[(]}}
// NONIA16-DAG: define{{.*}} @plain_function{{[(]}}
