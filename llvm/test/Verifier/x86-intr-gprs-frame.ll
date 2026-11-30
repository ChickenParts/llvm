; RUN: split-file %s %t
; RUN: opt -passes=verify -disable-output %t/valid.ll
; RUN: not opt -passes=verify -disable-output %t/bad-size.ll 2>&1 | FileCheck %s --check-prefix=FRAME
; RUN: not opt -passes=verify -disable-output %t/bad-address-space.ll 2>&1 | FileCheck %s --check-prefix=FRAME
; RUN: not opt -passes=verify -disable-output %t/byval.ll 2>&1 | FileCheck %s --check-prefix=FRAME
; RUN: not opt -passes=verify -disable-output %t/wrong-target.ll 2>&1 | FileCheck %s --check-prefix=FRAME
; RUN: not opt -passes=verify -disable-output %t/unmarked-byref.ll 2>&1 | FileCheck %s --check-prefix=LEGACY
; FRAME: i386 interrupt GPR frame requires one twelve-byte byref pointer
; LEGACY: Calling convention parameter requires byval

;--- valid.ll
 target triple = "i386-unknown-none-elf"
 define x86_intrcc void @valid(ptr byref([3 x i32]) %frame) #0 { ret void }
 attributes #0 = { "x86-interrupt-gprs"="1" }

;--- bad-size.ll
 target triple = "i386-unknown-none-elf"
 define x86_intrcc void @bad_size(ptr byref([2 x i32]) %frame) #0 { ret void }
 attributes #0 = { "x86-interrupt-gprs"="1" }

;--- byval.ll
 target triple = "i386-unknown-none-elf"
 define x86_intrcc void @byval_frame(ptr byval([3 x i32]) %frame) #0 { ret void }
 attributes #0 = { "x86-interrupt-gprs"="1" }

;--- bad-address-space.ll
 target triple = "i386-unknown-none-elf"
 define x86_intrcc void @bad_address_space(ptr addrspace(1) byref([3 x i32]) %frame) #0 { ret void }
 attributes #0 = { "x86-interrupt-gprs"="1" }

;--- unmarked-byref.ll
 target triple = "i386-unknown-none-elf"
 define x86_intrcc void @unmarked_byref(ptr byref([3 x i32]) %frame) { ret void }

;--- wrong-target.ll
 target triple = "x86_64-unknown-none-elf"
 define x86_intrcc void @wrong_target(ptr byref([3 x i32]) %frame) #0 { ret void }
 attributes #0 = { "x86-interrupt-gprs"="1" }
