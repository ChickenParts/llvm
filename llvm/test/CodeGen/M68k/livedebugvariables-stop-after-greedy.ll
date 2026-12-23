; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs -stop-after=greedy -o - %s | FileCheck %s --check-prefix=GREEDY
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs -stop-before=virt-reg-rewriter -o - %s | FileCheck %s --check-prefix=GREEDY
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs -stop-after=virt-reg-rewriter -o - %s | FileCheck %s --check-prefix=EMITTED
; RUN: llc -mtriple=m68k-next-nextstep -mcpu=M68040 -O1 -verify-machineinstrs -o /dev/null %s

; Stopping after greedy register allocation releases LiveDebugVariables before
; VirtRegRewriter has had a chance to emit the collected DBG_VALUEs. A
; truncated pipeline must not trigger the completed-pipeline assertion during
; analysis cleanup. The control below checks that the normal final rewriter
; still emits those locations.

; GREEDY: DBG_VALUE %fixed-stack.0
; GREEDY: DBG_VALUE {{[$]d0}}, $noreg
; EMITTED: DBG_VALUE %fixed-stack.0
; EMITTED: DBG_VALUE {{[$]d0}}, $noreg

target triple = "m68k-next-nextstep"

define i32 @f(i32 %x) !dbg !4 {
entry:
  call void @llvm.dbg.value(metadata i32 %x, metadata !8, metadata !DIExpression()), !dbg !9
  %v = add i32 %x, 1, !dbg !10
  call void @llvm.dbg.value(metadata i32 %v, metadata !8, metadata !DIExpression()), !dbg !11
  ret i32 %v, !dbg !12
}

declare void @llvm.dbg.value(metadata, metadata, metadata)

!llvm.dbg.cu = !{!0}
!llvm.module.flags = !{!3}
!0 = distinct !DICompileUnit(language: DW_LANG_C99, file: !1, producer: "issue107", isOptimized: true, runtimeVersion: 0, emissionKind: FullDebug)
!1 = !DIFile(filename: "minimal.c", directory: "/")
!2 = !{}
!3 = !{i32 2, !"Debug Info Version", i32 3}
!4 = distinct !DISubprogram(name: "f", scope: !1, file: !1, line: 1, type: !5, scopeLine: 1, spFlags: DISPFlagDefinition | DISPFlagOptimized, unit: !0, retainedNodes: !2)
!5 = !DISubroutineType(types: !6)
!6 = !{!7, !7}
!7 = !DIBasicType(name: "int", size: 32, encoding: DW_ATE_signed)
!8 = !DILocalVariable(name: "v", scope: !4, file: !1, line: 1, type: !7)
!9 = !DILocation(line: 1, column: 1, scope: !4)
!10 = !DILocation(line: 2, column: 1, scope: !4)
!11 = !DILocation(line: 2, column: 2, scope: !4)
!12 = !DILocation(line: 3, column: 1, scope: !4)
