; RUN: llc -mtriple=ia16-pc-msdos -mcpu=i386 -verify-machineinstrs -stop-after=finalize-isel < %s | FileCheck %s

declare void @llvm.x86.ia16.pm.memmove32(ptr addrspace(2))

; The register path only folds a private frame with visible initializing
; stores. An existing IR consumer can still supply a record at runtime.
define void @external_record(ptr addrspace(2) %record) {
; CHECK-LABEL: name: external_record
; CHECK: IA16_PM_MEMMOVE32 {{(killed )?}}%{{[0-9]+}}, implicit-def
  call void @llvm.x86.ia16.pm.memmove32(ptr addrspace(2) %record)
  ret void
}
