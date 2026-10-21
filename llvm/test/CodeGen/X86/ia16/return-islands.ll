; RUN: llc -verify-machineinstrs -mtriple=ia16-pc-msdos -mcpu=8086 -O=2 -filetype=asm %s -o - | FileCheck %s --check-prefix=ASM
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O=2 -function-sections -filetype=obj %s -o %t.o
; RUN: llvm-size -A %t.o | FileCheck %s --check-prefix=SIZE
; RUN: llvm-objdump --triple=ia16-pc-msdos -d %t.o | FileCheck %s --check-prefix=OBJ
; RUN: llc -mtriple=i386-pc-linux-gnu -mcpu=i386 -O=2 -filetype=asm %s -o - | FileCheck %s --check-prefix=I386
;
; f12 should turn its two long shared-return branches into short branches for
; a net three-byte saving. f10_b127/f10_b128 straddle the rel8 boundary,
; f11 has one unprofitable long exit, and range_apart has no pair of exits
; that can share a short-range return island. f10_b128 also contains an
; unsupported size-model instruction; the CFI, throwing, and ordinary -O2
; variants verify that those functions remain unchanged.
;
; ASM-LABEL: f10:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f10_b127:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f10_b128:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f11:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f12:
; ASM: jne [[F12ISLAND:[.]LBB[0-9]+_[0-9]+]]
; ASM: movw $2, %ax
; ASM: je [[F12CONT:[.]LBB[0-9]+_[0-9]+]]
; ASM: [[F12ISLAND]]:
; ASM-NEXT: popw %si
; ASM-NEXT: popw %bp
; ASM-NEXT: retw
; ASM: [[F12CONT]]:
; ASM: testw %ax, %ax
; ASM: jne [[F12RETURN:[.]LBB[0-9]+_[0-9]+]]
; ASM: [[F12RETURN]]:
; ASM-NEXT: popw %si
; ASM-NEXT: popw %bp
; ASM-NEXT: retw
; ASM-LABEL: f12_cfi:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f12_eh:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f12_o2:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: f12_eq:
; ASM: je [[EQISLAND:[.]LBB[0-9]+_[0-9]+]]
; ASM: movw $2, %ax
; ASM: jne [[EQCONT:[.]LBB[0-9]+_[0-9]+]]
; ASM: [[EQISLAND]]:
; ASM-NEXT: popw %si
; ASM-NEXT: popw %bp
; ASM-NEXT: retw
; ASM: [[EQCONT]]:
; ASM-LABEL: f12_os:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: range_apart:
; ASM: retw
; ASM-NOT: retw
; ASM-LABEL: non_return_target:
; ASM: retw
; ASM-NOT: retw
;
; The object has no near-JMP relaxation in f12, and its text section is
; three bytes smaller than the unmodified 180-byte baseline.
; SIZE: .text.f12 {{.*}}177
; OBJ-LABEL: <f10_b127>:
; OBJ-NOT: jmp
; OBJ: retw
; OBJ-NOT: jmp
; OBJ-LABEL: <f10_b128>:
; OBJ: je {{.*}}
; OBJ: jmp {{.*}}
; OBJ: retw
; OBJ-LABEL: <f12>:
; OBJ-NOT: jmp
; OBJ: retw
; OBJ-NOT: jmp
; OBJ-LABEL: <f12_cfi>:
; OBJ: jmp
; OBJ: retw
; OBJ-LABEL: <f12_eh>:
; OBJ: jmp
; OBJ: retw
; OBJ-LABEL: <f12_o2>:
; OBJ: jmp
; OBJ: retw
; OBJ-LABEL: <f12_eq>:
; OBJ-NOT: jmp
; OBJ: retw
;
; The same minsize IR is not transformed for 32-bit i386.
; I386-LABEL: f12:
; I386: retl
; I386-NOT: retl
; I386-LABEL: f12_cfi:
; I386: retl
; I386-NOT: retl
; I386-LABEL: f12_eh:
; I386: retl
; I386-NOT: retl
; I386-LABEL: f12_o2:
; I386: retl
; I386-NOT: retl
; I386-LABEL: f12_eq:

declare i16 @step(i16, i16) nounwind
declare void @pad() nounwind
declare void @pad_arg(i16) nounwind
declare i16 @may_throw(i16, i16)

attributes #0 = { minsize optsize nounwind }
attributes #1 = { optsize nounwind }
attributes #2 = { minsize optsize nounwind uwtable }
attributes #3 = { minsize optsize }
attributes #4 = { nounwind }
define i16 @f10(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ]
  ret i16 %result
}

define i16 @f10_b127(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  call void @pad_arg(i16 %a)
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ]
  ret i16 %result
}

define i16 @f10_b128(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %plus = add i16 %r1, 1
  call void @pad_arg(i16 %plus)
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ]
  ret i16 %result
}

define i16 @f11(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ]
  ret i16 %result
}

define i16 @f12(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  %c11 = icmp ne i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @step(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @f12_cfi(i16 %a) #2 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  %c11 = icmp ne i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @step(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @f12_eh(i16 %a) #3 {
check1:
  %r1 = call i16 @may_throw(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @may_throw(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @may_throw(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @may_throw(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @may_throw(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @may_throw(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @may_throw(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @may_throw(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @may_throw(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @may_throw(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @may_throw(i16 %a, i16 11)
  %c11 = icmp ne i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @may_throw(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @f12_o2(i16 %a) #4 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  %c11 = icmp ne i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @step(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @f12_eq(i16 %a) #0 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp eq i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp eq i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp eq i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp eq i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp eq i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp eq i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp eq i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp eq i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp eq i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp eq i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  %c11 = icmp eq i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @step(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @f12_os(i16 %a) #1 {
check1:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %check3
check3:
  %r3 = call i16 @step(i16 %a, i16 3)
  %c3 = icmp ne i16 %r3, 0
  br i1 %c3, label %cleanup, label %check4
check4:
  %r4 = call i16 @step(i16 %a, i16 4)
  %c4 = icmp ne i16 %r4, 0
  br i1 %c4, label %cleanup, label %check5
check5:
  %r5 = call i16 @step(i16 %a, i16 5)
  %c5 = icmp ne i16 %r5, 0
  br i1 %c5, label %cleanup, label %check6
check6:
  %r6 = call i16 @step(i16 %a, i16 6)
  %c6 = icmp ne i16 %r6, 0
  br i1 %c6, label %cleanup, label %check7
check7:
  %r7 = call i16 @step(i16 %a, i16 7)
  %c7 = icmp ne i16 %r7, 0
  br i1 %c7, label %cleanup, label %check8
check8:
  %r8 = call i16 @step(i16 %a, i16 8)
  %c8 = icmp ne i16 %r8, 0
  br i1 %c8, label %cleanup, label %check9
check9:
  %r9 = call i16 @step(i16 %a, i16 9)
  %c9 = icmp ne i16 %r9, 0
  br i1 %c9, label %cleanup, label %check10
check10:
  %r10 = call i16 @step(i16 %a, i16 10)
  %c10 = icmp ne i16 %r10, 0
  br i1 %c10, label %cleanup, label %check11
check11:
  %r11 = call i16 @step(i16 %a, i16 11)
  %c11 = icmp ne i16 %r11, 0
  br i1 %c11, label %cleanup, label %check12
check12:
  %r12 = call i16 @step(i16 %a, i16 12)
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %check1 ], [ %r2, %check2 ], [ %r3, %check3 ], [ %r4, %check4 ], [ %r5, %check5 ], [ %r6, %check6 ], [ %r7, %check7 ], [ %r8, %check8 ], [ %r9, %check9 ], [ %r10, %check10 ], [ %r11, %check11 ], [ %r12, %check12 ]
  ret i16 %result
}

define i16 @range_apart(i16 %a) #0 {
entry:
  %r1 = call i16 @step(i16 %a, i16 1)
  %c1 = icmp ne i16 %r1, 0
  br i1 %c1, label %cleanup, label %check2
check2:
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  %r2 = call i16 @step(i16 %a, i16 2)
  %c2 = icmp ne i16 %r2, 0
  br i1 %c2, label %cleanup, label %done
done:
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  call void @pad()
  br label %cleanup
cleanup:
  %result = phi i16 [ %r1, %entry ], [ %r2, %check2 ], [ %r2, %done ]
  ret i16 %result
}

define void @non_return_target(i1 %take) #0 {
entry:
  br i1 %take, label %work, label %next
work:
  call void @pad()
  br label %cleanup
next:
  call void @pad()
  br label %cleanup
cleanup:
  ret void
}
