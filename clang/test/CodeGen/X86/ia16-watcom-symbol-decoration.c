// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple=ia16-pc-msdos -fwatcom-compat -emit-llvm -o - %s | FileCheck %s --check-prefix=IA16
// RUN: %clang_cc1 -triple=ia16-pc-msdos -emit-llvm -o - %s | FileCheck %s --check-prefix=NO-PROFILE
// RUN: %clang_cc1 -triple=i386-pc-linux-gnu -fwatcom-compat -DOMIT_WATCOM_PRAGMA -emit-llvm -o - %s | FileCheck %s --check-prefix=NONIA16

extern int external_data;
int defined_data = 7;
static int static_data = 9;

extern int __watcall external_watcall(int);
int __watcall defined_watcall(int value) { return value + external_data; }

extern int __cdecl external_cdecl(int);
int __cdecl defined_cdecl(int value) { return external_cdecl(value) + 1; }
typedef int __cdecl CdeclFunction(int);
extern CdeclFunction typedef_cdecl;
extern int __stdcall external_stdcall(int);
int __stdcall defined_stdcall(int value) { return external_stdcall(value) + 2; }

__cdecl int cdecl_keyword_prefix(int value) { return value + 8; }
int __cdecl cdecl_keyword_before_default(int);
int cdecl_keyword_before_default(int);
int __cdecl cdecl_keyword_before_default(int);
int cdecl_keyword_before_default(int value) { return value + 4; }

int __attribute__((cdecl)) cdecl_attribute_before_default(int);
int cdecl_attribute_before_default(int value) { return value + 5; }

int __cdecl cdecl_alias(int value) __asm__("exact_cdecl_symbol");
int __cdecl cdecl_alias(int value) { return value + 6; }

int __watcall redeclared_watcall(int);
int redeclared_watcall(int value) { return value; }

static int __watcall static_watcall(int value) { return value + static_data; }
static int __cdecl static_cdecl(int value) { return value + 10; }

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
         external_cdecl(value) + defined_cdecl(value) +
         external_stdcall(value) + defined_stdcall(value) +
         typedef_cdecl(value) +
         cdecl_keyword_before_default(value) +
         cdecl_attribute_before_default(value) + cdecl_alias(value) +
         redeclared_watcall(value) + static_watcall(value) +
         static_cdecl(value) +
         pragma_alias(value) + pragma_no_alias(value) + asm_alias(value) +
         external_data + defined_data +
         static_data + asm_data;
}

// IA16-DAG: @_external_data = external global i16
// IA16-DAG: @_defined_data = global i16 7
// IA16-DAG: @_static_data = internal global i16 9
// IA16-DAG: declare{{.*}} x86_watcallcc {{.*}} @external_watcall_{{[(]}}
// IA16-DAG: define{{.*}} x86_watcallcc {{.*}} @defined_watcall_{{[(]}}
// IA16-DAG: declare{{.*}} @_external_cdecl(
// IA16-DAG: define{{.*}} @_defined_cdecl(
// IA16-DAG: declare{{.*}} @_typedef_cdecl(
// IA16-DAG: declare x86_stdcall16cc{{.*}} @_external_stdcall(
// IA16-DAG: define{{.*}} x86_stdcall16cc{{.*}} @_defined_stdcall(
// IA16-DAG: call addrspace(1) i16 @_external_cdecl(
// IA16-DAG: call x86_stdcall16cc addrspace(1) i16 @_external_stdcall(
// IA16-DAG: define{{.*}} @_cdecl_keyword_prefix(
// IA16-DAG: define{{.*}} @_cdecl_keyword_before_default(
// IA16-DAG: define{{.*}} @_cdecl_attribute_before_default(
// IA16-DAG: @exact_cdecl_symbol
// IA16-DAG: define{{.*}} x86_watcallcc {{.*}} @redeclared_watcall_{{[(]}}
// IA16-DAG: define internal x86_watcallcc {{.*}} @static_watcall_{{[(]}}
// IA16-DAG: define internal {{.*}} @_static_cdecl(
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
// NO-PROFILE-DAG: declare{{.*}} @external_cdecl(
// NO-PROFILE-DAG: define{{.*}} @defined_cdecl(
// NO-PROFILE-DAG: declare{{.*}} @external_stdcall(
// NO-PROFILE-DAG: define{{.*}} x86_stdcall16cc{{.*}} @defined_stdcall(
// NO-PROFILE-DAG: define{{.*}} @cdecl_keyword_prefix(
// NO-PROFILE-DAG: define{{.*}} x86_watcallcc {{.*}} @redeclared_watcall{{[(]}}
// NO-PROFILE-DAG: define internal {{.*}} @static_cdecl(
// NO-PROFILE-DAG: define{{.*}} @plain_function{{[(]}}

// The driver rejects the profile for non-IA16 targets; the cc1 guard also
// keeps names unchanged if the language option is supplied directly.
// NONIA16-DAG: @external_data = external global i32
// NONIA16-DAG: @defined_data = global i32 7
// NONIA16-DAG: @static_data = internal global i32 9
// NONIA16-DAG: declare{{.*}} x86_watcallcc {{.*}} @external_watcall{{[(]}}
// NONIA16-DAG: define{{.*}} x86_watcallcc {{.*}} @defined_watcall{{[(]}}
// NONIA16-DAG: declare{{.*}} @external_cdecl(
// NONIA16-DAG: define{{.*}} @defined_cdecl(
// NONIA16-DAG: declare{{.*}} @external_stdcall(
// NONIA16-DAG: define{{.*}} @defined_stdcall(
// NONIA16-DAG: define internal {{.*}} @static_cdecl(
// NONIA16-DAG: define{{.*}} @plain_function{{[(]}}
