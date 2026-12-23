target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16:16:16-p4:32:16-p5:16:16-p6:32:16-p7:16:16-i1:8:8-i8:8:8-i16:16:16-i32:16:32-i64:16:64-f32:16:32-f64:16:64-a:0:16-A2-n8:16-S16"
target triple = "ia16-pc-msdos"

define i16 @small_model() {
  ret i16 1
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"small"}
