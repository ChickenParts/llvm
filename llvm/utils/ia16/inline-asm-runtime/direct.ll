; Direct IR operands exercise the constant-pool and scalar-spill paths.
define i16 @direct_pool() addrspace(1) noinline {
  %r = call i16 asm sideeffect "movw $1, $0", "=r,m"(i16 42)
  ret i16 %r
}
define i16 @direct_spill(i16 %x) addrspace(1) noinline {
  %r = call i16 asm sideeffect "movw $1, $0", "=r,m"(i16 %x)
  ret i16 %r
}

!llvm.module.flags = !{!0}
!0 = !{i32 1, !"target-abi", !"__IA16_MODEL__"}
