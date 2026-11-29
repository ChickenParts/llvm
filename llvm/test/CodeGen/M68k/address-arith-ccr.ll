; RUN: llc -mtriple=m68k-linux -stop-after=prolog-epilog -verify-machineinstrs %s -o - | FileCheck %s
; ADDA/SUBA stack adjustments preserve CCR and have no implicit CCR def.
; CHECK-LABEL: name: frame
; CHECK: $sp = frame-setup SUB32ai $sp, 16{{$}}
; CHECK: $sp = frame-destroy ADD32ai $sp, 16{{$}}
define void @frame() {
  %buffer = alloca [16 x i8], align 2
  store volatile i8 1, ptr %buffer
  ret void
}
