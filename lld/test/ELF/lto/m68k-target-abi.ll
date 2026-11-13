; REQUIRES: m68k
; RUN: split-file %s %t
; RUN: opt -thinlto-bc -unified-lto %t/gnu.ll -o %t/gnu.bc
; RUN: opt -thinlto-bc -unified-lto %t/align-int.ll -o %t/align-int.bc
; RUN: opt -thinlto-bc -unified-lto %t/legacy-gnu.ll -o %t/legacy-gnu.bc
; RUN: opt -thinlto-bc -unified-lto %t/legacy-align-int.ll -o %t/legacy-align-int.bc
; RUN: opt -thinlto-bc -unified-lto %t/default-netbsd.ll -o %t/default-netbsd.bc
; RUN: opt -thinlto-bc -unified-lto %t/bad-abi.ll -o %t/bad-abi.bc
; RUN: opt -thinlto-bc -unified-lto %t/bad-layout.ll -o %t/bad-layout.bc
; RUN: opt -thinlto-bc -unified-lto %t/noncanonical-layout.ll -o %t/noncanonical-layout.bc
; RUN: llvm-as %t/empty-layout.ll -o %t/empty-layout.bc
; RUN: opt -disable-verify -thinlto-bc -unified-lto %t/bad-type.ll -o %t/bad-type.bc
; RUN: opt -thinlto-bc -unified-lto %t/archive-align-int.ll -o %t/archive-align-int.bc
; RUN: llvm-ar rcs %t/libunused.a %t/archive-align-int.bc
; RUN: ld.lld --shared --lto=full %t/gnu.bc -o %t/gnu.full
; RUN: llvm-readobj --file-headers %t/gnu.full | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=thin %t/gnu.bc -o %t/gnu.thin
; RUN: llvm-readobj --file-headers %t/gnu.thin | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=full %t/align-int.bc -o %t/align-int.full
; RUN: llvm-readobj --file-headers %t/align-int.full | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=thin %t/align-int.bc -o %t/align-int.thin
; RUN: llvm-readobj --file-headers %t/align-int.thin | FileCheck %s --check-prefix=ELF
; RUN: ld.lld -mllvm -target-abi=align-int --shared --lto=full %t/align-int.bc -o %t/align-int-option.full
; RUN: ld.lld -mllvm -target-abi=align-int --shared --lto=thin %t/align-int.bc -o %t/align-int-option.thin
; RUN: ld.lld --shared --lto=full %t/legacy-gnu.bc -o %t/legacy-gnu.full
; RUN: llvm-readobj --file-headers %t/legacy-gnu.full | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=thin %t/legacy-gnu.bc -o %t/legacy-gnu.thin
; RUN: llvm-readobj --file-headers %t/legacy-gnu.thin | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=full %t/legacy-align-int.bc -o %t/legacy-align-int.full
; RUN: llvm-readobj --file-headers %t/legacy-align-int.full | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=thin %t/legacy-align-int.bc -o %t/legacy-align-int.thin
; RUN: llvm-readobj --file-headers %t/legacy-align-int.thin | FileCheck %s --check-prefix=ELF
; RUN: ld.lld --shared --lto=full %t/default-netbsd.bc -o %t/default-netbsd.full
; RUN: ld.lld --shared --lto=thin %t/default-netbsd.bc -o %t/default-netbsd.thin
; RUN: ld.lld --shared --lto=full %t/gnu.bc %t/legacy-gnu.bc -o %t/matching-a.full
; RUN: ld.lld --shared --lto=full %t/legacy-gnu.bc %t/gnu.bc -o %t/matching-b.full
; RUN: ld.lld --shared --lto=thin %t/gnu.bc %t/legacy-gnu.bc -o %t/matching-a.thin
; RUN: ld.lld --shared --lto=thin %t/legacy-gnu.bc %t/gnu.bc -o %t/matching-b.thin
; RUN: ld.lld --shared --lto=full %t/align-int.bc %t/legacy-align-int.bc -o %t/matching-align-a.full
; RUN: ld.lld --shared --lto=full %t/legacy-align-int.bc %t/align-int.bc -o %t/matching-align-b.full
; RUN: ld.lld --shared --lto=thin %t/align-int.bc %t/legacy-align-int.bc -o %t/matching-align-a.thin
; RUN: ld.lld --shared --lto=thin %t/legacy-align-int.bc %t/align-int.bc -o %t/matching-align-b.thin
; RUN: not ld.lld --shared --lto=full %t/gnu.bc %t/align-int.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=full %t/align-int.bc %t/gnu.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=thin %t/gnu.bc %t/align-int.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=thin %t/align-int.bc %t/gnu.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=full %t/gnu.bc %t/legacy-align-int.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=thin %t/legacy-align-int.bc %t/gnu.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld -mllvm -target-abi=align-int --shared --lto=full %t/gnu.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=OPTION-MISMATCH
; RUN: not ld.lld -mllvm -target-abi=align-int --shared --lto=thin %t/gnu.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=OPTION-MISMATCH
; RUN: ld.lld --shared --lto=full %t/gnu.bc %t/libunused.a -o %t/unselected.full
; RUN: ld.lld --shared --lto=thin %t/gnu.bc %t/libunused.a -o %t/unselected.thin
; RUN: not ld.lld --shared --lto=full --undefined=archive_align_int_fn %t/gnu.bc %t/libunused.a -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=thin --undefined=archive_align_int_fn %t/gnu.bc %t/libunused.a -o /dev/null 2>&1 | FileCheck %s --check-prefix=MIXED
; RUN: not ld.lld --shared --lto=full %t/bad-abi.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-ABI
; RUN: not ld.lld --shared --lto=thin %t/bad-abi.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-ABI
; RUN: not ld.lld --shared --lto=full %t/bad-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-LAYOUT
; RUN: not ld.lld --shared --lto=thin %t/bad-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-LAYOUT
; RUN: not ld.lld --shared --lto=full %t/noncanonical-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=NONCANONICAL
; RUN: not ld.lld --shared --lto=thin %t/noncanonical-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=NONCANONICAL
; RUN: not ld.lld --shared --lto=full %t/empty-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=EMPTY-LAYOUT
; RUN: not ld.lld --shared --lto=thin %t/empty-layout.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=EMPTY-LAYOUT
; RUN: not ld.lld --shared --lto=full %t/bad-type.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-TYPE
; RUN: not ld.lld --shared --lto=thin %t/bad-type.bc -o /dev/null 2>&1 | FileCheck %s --check-prefix=BAD-TYPE

; ELF: Class: 32-bit
; ELF: DataEncoding: BigEndian
; ELF: Machine: EM_68K (0x4)

; MIXED: incompatible M68k scalar alignment target-abi values
; OPTION-MISMATCH: conflicts with LTO target ABI option 'align-int'
; BAD-ABI: unsupported M68k target-abi 'bogus'
; BAD-LAYOUT: M68k target-abi 'align-int' does not match the module data layout
; NONCANONICAL: M68k bitcode has a noncanonical data layout without a target-abi module flag
; EMPTY-LAYOUT: input module has no datalayout
; BAD-TYPE: malformed M68k target-abi module flag (expected a string)

;--- gnu.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @gnu_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"gnu"}

;--- align-int.ll
target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @align_int_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"align-int"}

;--- noncanonical-layout.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:8-n8:16:32-S8"
target triple = "m68k-unknown-linux-gnu"

define void @noncanonical_layout_fn() {
  ret void
}

;--- empty-layout.ll
target triple = "m68k-unknown-linux-gnu"

define void @empty_layout_fn() {
  ret void
}

;--- default-netbsd.ll
target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:32-n8:16:32-S32"
target triple = "m68k-unknown-netbsd"

define void @netbsd_default_abi_fn() {
  ret void
}

;--- bad-type.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @bad_type_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", i32 7}

;--- archive-align-int.ll
target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @archive_align_int_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"align-int"}

;--- legacy-gnu.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @legacy_gnu_fn() {
  ret void
}

;--- legacy-align-int.ll
target datalayout = "E-m:e-p:32:32:32-i8:8:8-i16:16:16-i32:32:32-i64:32:32-i128:32:32-f32:32:32-f64:32:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @legacy_align_int_fn() {
  ret void
}

;--- bad-abi.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @bad_abi_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"bogus"}

;--- bad-layout.ll
target datalayout = "E-m:e-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S16"
target triple = "m68k-unknown-linux-gnu"

define void @bad_layout_fn() {
  ret void
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"align-int"}
