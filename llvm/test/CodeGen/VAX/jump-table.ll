; RUN: llc -mtriple=vax-unknown-none -relocation-model=static -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,STATIC
; RUN: llc -mtriple=vax-unknown-none -relocation-model=pic -verify-machineinstrs < %s | FileCheck %s --check-prefixes=CHECK,PIC

; The alternating destinations keep the cases from merging into ranges.
; VAX's jump-table threshold is 100 clusters.
define i32 @table(i32 %x) {
; CHECK-LABEL: table:
; CHECK:       movab [[TABLE:.LJTI[0-9_]+]], %r{{[0-9]+}}
; CHECK:       jmp (%r{{[0-9]+}})
; CHECK:       [[TABLE]]:
; STATIC:      .long .LBB{{[0-9_]+}}{{[[:space:]]*$}}
; PIC:         .long .LBB{{[0-9_]+}}-[[TABLE]]
  switch i32 %x, label %default [
    i32 0, label %c0
    i32 1, label %c1
    i32 2, label %c2
    i32 3, label %c3
    i32 4, label %c0
    i32 5, label %c1
    i32 6, label %c2
    i32 7, label %c3
    i32 8, label %c0
    i32 9, label %c1
    i32 10, label %c2
    i32 11, label %c3
    i32 12, label %c0
    i32 13, label %c1
    i32 14, label %c2
    i32 15, label %c3
    i32 16, label %c0
    i32 17, label %c1
    i32 18, label %c2
    i32 19, label %c3
    i32 20, label %c0
    i32 21, label %c1
    i32 22, label %c2
    i32 23, label %c3
    i32 24, label %c0
    i32 25, label %c1
    i32 26, label %c2
    i32 27, label %c3
    i32 28, label %c0
    i32 29, label %c1
    i32 30, label %c2
    i32 31, label %c3
    i32 32, label %c0
    i32 33, label %c1
    i32 34, label %c2
    i32 35, label %c3
    i32 36, label %c0
    i32 37, label %c1
    i32 38, label %c2
    i32 39, label %c3
    i32 40, label %c0
    i32 41, label %c1
    i32 42, label %c2
    i32 43, label %c3
    i32 44, label %c0
    i32 45, label %c1
    i32 46, label %c2
    i32 47, label %c3
    i32 48, label %c0
    i32 49, label %c1
    i32 50, label %c2
    i32 51, label %c3
    i32 52, label %c0
    i32 53, label %c1
    i32 54, label %c2
    i32 55, label %c3
    i32 56, label %c0
    i32 57, label %c1
    i32 58, label %c2
    i32 59, label %c3
    i32 60, label %c0
    i32 61, label %c1
    i32 62, label %c2
    i32 63, label %c3
    i32 64, label %c0
    i32 65, label %c1
    i32 66, label %c2
    i32 67, label %c3
    i32 68, label %c0
    i32 69, label %c1
    i32 70, label %c2
    i32 71, label %c3
    i32 72, label %c0
    i32 73, label %c1
    i32 74, label %c2
    i32 75, label %c3
    i32 76, label %c0
    i32 77, label %c1
    i32 78, label %c2
    i32 79, label %c3
    i32 80, label %c0
    i32 81, label %c1
    i32 82, label %c2
    i32 83, label %c3
    i32 84, label %c0
    i32 85, label %c1
    i32 86, label %c2
    i32 87, label %c3
    i32 88, label %c0
    i32 89, label %c1
    i32 90, label %c2
    i32 91, label %c3
    i32 92, label %c0
    i32 93, label %c1
    i32 94, label %c2
    i32 95, label %c3
    i32 96, label %c0
    i32 97, label %c1
    i32 98, label %c2
    i32 99, label %c3
  ]
c0:
  ret i32 37
c1:
  ret i32 3
c2:
  ret i32 71
c3:
  ret i32 11
default:
  ret i32 -1
}
