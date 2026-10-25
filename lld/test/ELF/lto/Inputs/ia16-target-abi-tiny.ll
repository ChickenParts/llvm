target triple = "ia16-pc-msdos"

define i16 @tiny_model() {
  ret i16 1
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"tiny"}
