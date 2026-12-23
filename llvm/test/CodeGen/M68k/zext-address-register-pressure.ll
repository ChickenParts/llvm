target datalayout = "E-m:o-p:32:16:32-i8:8:8-i16:16:16-i32:16:32-i64:16:32-i128:16:32-f32:16:32-f64:16:32-a:0:16-n8:16:32-S32"
target triple = "m68k-next-nextstep"
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs -stop-before=greedy %s -o - | FileCheck %s --check-prefix=PRE-RA
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs %s -o /dev/null

; Function Attrs: noinline nounwind
define i32 @pressure_asm(ptr nofree noundef captures(address) %base, i16 noundef zeroext %index, ptr nofree noundef captures(address) %out, i32 noundef %x0, i32 noundef %x1, i32 noundef %x2, i32 noundef %x3, i32 noundef %x4, i32 noundef %x5, i32 noundef %x6, i32 noundef %x7) local_unnamed_addr #0 {
entry:
  %0 = tail call { i32, i32, i32, i32, i32, i32, i32, i32 } asm sideeffect "", "=d,=d,=d,=d,=d,=d,=d,=d,0,1,2,3,4,5,6,7"(i32 %x0, i32 %x1, i32 %x2, i32 %x3, i32 %x4, i32 %x5, i32 %x6, i32 %x7) #1, !srcloc !7
  %asmresult = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 0
  %asmresult1 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 1
  %asmresult2 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 2
  %asmresult3 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 3
  %asmresult4 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 4
  %asmresult5 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 5
  %asmresult6 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 6
  %asmresult7 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %0, 7
  %conv = zext i16 %index to i32
  %mul = shl nuw nsw i32 %conv, 1
  %add.ptr = getelementptr inbounds nuw i8, ptr %base, i32 %mul
  %1 = load i16, ptr %add.ptr, align 2, !tbaa !8
  store volatile i16 %1, ptr %out, align 2, !tbaa !8
  %add.ptr8 = getelementptr inbounds nuw i8, ptr %base, i32 2
  %conv9 = zext i16 %1 to i32
  %add.ptr10 = getelementptr inbounds nuw i8, ptr %add.ptr8, i32 %conv9
  %2 = load volatile i8, ptr %add.ptr10, align 1, !tbaa !10
  %conv11 = zext i8 %2 to i32
  %3 = tail call { i32, i32, i32, i32, i32, i32, i32, i32 } asm sideeffect "", "=d,=d,=d,=d,=d,=d,=d,=d,0,1,2,3,4,5,6,7"(i32 %asmresult, i32 %asmresult1, i32 %asmresult2, i32 %asmresult3, i32 %asmresult4, i32 %asmresult5, i32 %asmresult6, i32 %asmresult7) #1, !srcloc !11
  %asmresult12 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 0
  %asmresult13 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 1
  %asmresult14 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 2
  %asmresult15 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 3
  %asmresult16 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 4
  %asmresult17 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 5
  %asmresult18 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 6
  %asmresult19 = extractvalue { i32, i32, i32, i32, i32, i32, i32, i32 } %3, 7
  %add = add i32 %asmresult12, %conv11
  %add20 = add i32 %add, %asmresult13
  %add21 = add i32 %add20, %asmresult14
  %add22 = add i32 %add21, %asmresult15
  %add23 = add i32 %add22, %asmresult16
  %add24 = add i32 %add23, %asmresult17
  %add25 = add i32 %add24, %asmresult18
  %add26 = add i32 %add25, %asmresult19
  ret i32 %add26
}

define i32 @sign_extend_index(ptr %base, i32 %offset, ptr %out) local_unnamed_addr #0 {
entry:
  %p = getelementptr i8, ptr %base, i32 %offset
  %v = load i16, ptr %p, align 2
  store volatile i16 %v, ptr %out, align 2
  %ext = sext i16 %v to i32
  %p2 = getelementptr i8, ptr %base, i32 %ext
  %b = load volatile i8, ptr %p2, align 1
  %ret = zext i8 %b to i32
  ret i32 %ret
}

attributes #0 = { noinline nounwind "no-builtin-va_end" "no-trapping-math"="true" "stack-protector-buffer-size"="8" "target-cpu"="M68040" "target-features"="-isa-68881,-isa-68882" }
attributes #1 = { nounwind }

!llvm.module.flags = !{!0}
!llvm.errno.tbaa = !{!2}

!0 = !{i32 1, !"wchar_size", i32 2}
!2 = !{!3, !4, i64 0}
!3 = !{!"__libc_errno", !4, i64 0}
!4 = !{!"int", !5, i64 0}
!5 = !{!"omnipotent char", !6, i64 0}
!6 = !{!"Simple C/C++ TBAA"}
!7 = !{i64 260}
!8 = !{!9, !9, i64 0}
!9 = !{!"short", !5, i64 0}
!10 = !{!5, !5, i64 0}
!11 = !{i64 546}

; The register-to-register 16-to-32 extension results feed indexed address
; calculations while data registers are live. Keep both pseudos in a
; data-register class for zero extension; MOVEA.W also supports sign extension.
; PRE-RA: :dr32 = MOVZXd32r16
; PRE-RA: :xr32 = MOVSXr32r16
