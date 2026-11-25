; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs -enable-new-pm < %s | FileCheck %s

; The carry-derived result is already 0 or 1 in AX. Re-extending the i8
; boolean must not add an AND mask after the word result is formed.
define i16 @boolean_from_byte(i8 %failed) minsize optsize !dbg !3 {
entry:
  #dbg_value(i8 %failed, !7, !DIExpression(), !8)
  %ok = icmp eq i8 %failed, 0, !dbg !8
  %ret = zext i1 %ok to i16, !dbg !8
  ret i16 %ret, !dbg !8
}

; CHECK-LABEL: boolean_from_byte:
; CHECK:       sbbw %ax, %ax
; CHECK-NEXT:  incw %ax
; CHECK-NOT:   andw $255, %ax
; CHECK:       retw

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!2}
!0 = distinct !DICompileUnit(language: DW_LANG_C, file: !1, isOptimized: true, emissionKind: FullDebug)
!1 = !DIFile(filename: "boolean.c", directory: "")
!2 = !{i32 2, !"Debug Info Version", i32 3}
!3 = distinct !DISubprogram(name: "boolean_from_byte", scope: !1, file: !1, line: 1, type: !4, spFlags: DISPFlagDefinition, unit: !0)
!4 = !DISubroutineType(types: !5)
!5 = !{!9, !6}
!6 = !DIBasicType(name: "unsigned char", size: 8, encoding: DW_ATE_unsigned_char)
!7 = !DILocalVariable(name: "failed", arg: 1, scope: !3, file: !1, line: 1, type: !6)
!8 = !DILocation(line: 1, scope: !3)
!9 = !DIBasicType(name: "unsigned short", size: 16, encoding: DW_ATE_unsigned)
