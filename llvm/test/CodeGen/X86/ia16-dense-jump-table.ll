; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -verify-machineinstrs %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=tiny -O2 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=medium -O2 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O2 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O2 %s -o - | FileCheck %s
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -basic-block-sections=all -O2 %s -o - | FileCheck %s --check-prefix=NOJT
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -basic-block-sections=all -O2 -filetype=obj %s -o %t.bb.obj
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O2 -filetype=obj %s -o %t.o
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=compact -O2 -verify-machineinstrs -filetype=obj %s -o %t.compact.o
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=large -O2 -verify-machineinstrs -filetype=obj %s -o %t.large.o
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -O2 -filetype=obj %s -o %t.obj
; RUN: llc -mtriple=ia16-none-omf -mcpu=8086 -basic-block-sections=all -O2 %s -o - | FileCheck %s --check-prefix=NOJT
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -stop-after=finalize-isel %s -o - | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -stop-after=finalize-isel %s -o %t.mir
; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -x mir -run-pass=none %t.mir -o - | FileCheck %s --check-prefix=MIR
;
; Address selection must scale explicitly before using an encodable 16-bit
; single-register table address. Never silently drop a scaled index.
; CHECK-LABEL: table_dispatch:
; CHECK-NOT: table_dispatch-{{"}}
; CHECK: movw $table_dispatch, %ax
; CHECK-NOT: LJTI0_0-{{"}}
; CHECK: addw %cs:.LJTI0_0({{.*}}), %ax
; CHECK: jmpw *
; CHECK: .LJTI
; CHECK: .short {{.*}}-table_dispatch
; NOJT-LABEL: table_dispatch:
; NOJT: cmpw $8
; NOJT-NOT: jmpw *
; NOJT-NOT: .LJTI0_0
; MIR: kind: custom16

define i16 @table_dispatch(i16 %x) minsize {
  switch i16 %x, label %other [
    i16 0, label %case0
    i16 1, label %case1
    i16 2, label %case2
    i16 3, label %case3
    i16 4, label %case4
    i16 5, label %case5
    i16 6, label %case6
    i16 7, label %case7
    i16 8, label %case8
  ]
case0:
  call void @action0()
  ret i16 1
case1:
  call void @action1()
  ret i16 2
case2:
  call void @action2()
  ret i16 3
case3:
  call void @action3()
  ret i16 4
case4:
  call void @action4()
  ret i16 5
case5:
  call void @action5()
  ret i16 6
case6:
  call void @action6()
  ret i16 7
case7:
  call void @action7()
  ret i16 8
case8:
  call void @action8()
  ret i16 9
other:
  ret i16 -1
}
declare void @action0()
declare void @action1()
declare void @action2()
declare void @action3()
declare void @action4()
declare void @action5()
declare void @action6()
declare void @action7()
declare void @action8()
