// REQUIRES: x86-registered-target
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -emit-pch -x c-header %s -o %t.pch
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -include-pch %t.pch -emit-llvm %s -o - | FileCheck %s
// RUN: %clang_cc1 -triple ia16-pc-msdos -fwatcom-compat -include %s -emit-llvm %s -o - | FileCheck %s

// CHECK-LABEL: define{{.*}} @consume(
// CHECK: call x86_watcallcc addrspace(1) i16 @serialized_name(i16{{.*}}) #[[CALL:[0-9]+]]
// CHECK: declare x86_watcallcc i16 @serialized_name(i16{{.*}}){{.*}} #[[DECL:[0-9]+]]
// CHECK-DAG: attributes #[[DECL]] = {{.*}}"watcom_modify_si" "watcom_parm_bx" "watcom_value_dx"
// CHECK-DAG: attributes #[[CALL]] = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_si" "watcom_parm_bx" "watcom_value_dx" }

#ifndef WATCOM_PCH_HEADER
#define WATCOM_PCH_HEADER
#pragma aux persisted "serialized_name" parm [bx] value [dx] modify [si]
unsigned short persisted(unsigned short);
unsigned short persisted(unsigned short);

#else
// A redeclaration after deserialization must preserve the entire custom ABI.
unsigned short persisted(unsigned short);
unsigned short consume(unsigned short value) { return persisted(value); }
#endif
