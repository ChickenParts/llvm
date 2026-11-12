; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68000 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; RUN: llc -mtriple=m68k-linux-gnu -mcpu=M68010 -relocation-model=pic -code-model=large -filetype=obj < %s -o %t
; RUN: llvm-readobj -r %t | FileCheck %s
; CHECK-DAG: R_68K_TLS_GD32 gd
; CHECK-DAG: R_68K_TLS_LDM32 ld
; CHECK-DAG: R_68K_TLS_LDO32 ld
; CHECK-DAG: R_68K_TLS_IE32 ie
; CHECK-DAG: R_68K_TLS_LE32 le
; CHECK-NOT: R_68K_TLS_GD16
; CHECK-NOT: R_68K_TLS_LDM16
; CHECK-NOT: R_68K_TLS_IE16
@gd = external thread_local global i32
@ld = internal thread_local(localdynamic) global i32 0
@ie = external thread_local(initialexec) global i32
@le = external thread_local(localexec) global i32
define ptr @get_gd() { ret ptr @gd }
define ptr @get_ld() { ret ptr @ld }
define ptr @get_ie() { ret ptr @ie }
define ptr @get_le() { ret ptr @le }
