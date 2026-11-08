; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
; LLVM-level acceptance while the C spelling is under development.
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
declare i16 @helper(i16) addrspace(5)
declare x86_watcallcc i1 @asm_cf_set() addrspace(5) #0
declare x86_watcallcc i1 @asm_cf_clear() addrspace(5) #0
declare x86_watcallcc i32 @asm_ax_cf_set() addrspace(5) #1
declare x86_watcallcc i32 @asm_ax_cf_clear() addrspace(5) #1
declare x86_watcallcc i16 @asm_exact_ax(i16) addrspace(5) #2

define x86_watcallcc i1 @cf_nonleaf(i16 %v) addrspace(5) #0 {
  %slot = alloca i16, addrspace(2)
  %h = call addrspace(5) i16 @helper(i16 %v)
  store volatile i16 %h, ptr addrspace(2) %slot
  %r = load volatile i16, ptr addrspace(2) %slot
  %c = icmp ne i16 %r, 0
  ret i1 %c
}

define x86_watcallcc i32 @ax_cf_nonleaf(i16 %v, i16 %c) addrspace(5) #1 {
  %slot = alloca i16, addrspace(2)
  %h = call addrspace(5) i16 @helper(i16 %c)
  store volatile i16 %h, ptr addrspace(2) %slot
  %r = load volatile i16, ptr addrspace(2) %slot
  %b = and i16 %r, 1
  %hi = zext i16 %b to i32
  %shift = shl i32 %hi, 16
  %lo = zext i16 %v to i32
  %packed = or i32 %lo, %shift
  ret i32 %packed
}

define x86_watcallcc i1 @cf_far(i16 %v) addrspace(6) #0 {
  %h = call addrspace(5) i16 @helper(i16 %v)
  %c = icmp ne i16 %h, 0
  ret i1 %c
}

define x86_watcallcc i16 @probe_far(i32 %raw) addrspace(5) {
  %fn = inttoptr i32 %raw to ptr addrspace(6)
  %c = call x86_watcallcc addrspace(6) i1 %fn() #0
  %r = zext i1 %c to i16
  ret i16 %r
}

define x86_watcallcc i16 @exact_impl(i16 %v) addrspace(5) #2 {
  %ignored = call i16 asm sideeffect "incw $0", "={bx},0"(i16 %v)
  %r = add i16 %v, 1
  ret i16 %r
}

define x86_watcallcc i16 @exact_identity(i16 %v) addrspace(5) #6 {
  ret i16 %v
}

define x86_watcallcc i1 @exact_cf_false() addrspace(5) #7 {
  ret i1 false
}

define x86_watcallcc i1 @exact_cf_true() addrspace(5) #7 {
  ret i1 true
}

define x86_watcallcc ptr addrspace(3) @exact_far_next(ptr addrspace(3) %p) addrspace(5) #3 {
  %slot = alloca i16, addrspace(2)
  store volatile i16 1, ptr addrspace(2) %slot
  call void asm sideeffect "movw $0, %es", "r,~{es}"(i16 12288)
  %step = load volatile i16, ptr addrspace(2) %slot
  %next = getelementptr i8, ptr addrspace(3) %p, i16 %step
  ret ptr addrspace(3) %next
}

define x86_watcallcc void @exact_es_clobber() addrspace(5) #4 {
  call void asm sideeffect "movw $0, %es", "r,~{es}"(i16 12288)
  ret void
}

define x86_watcallcc i1 @exact_cf(i16 %v) addrspace(5) #5 {
  %slot = alloca i16, addrspace(2)
  store volatile i16 %v, ptr addrspace(2) %slot
  %loaded = load volatile i16, ptr addrspace(2) %slot
  %result = icmp ne i16 %loaded, 0
  ret i1 %result
}

define i16 @probe() addrspace(5) {
  %a = call x86_watcallcc addrspace(5) i1 @asm_cf_set() #0
  %b = call x86_watcallcc addrspace(5) i1 @asm_cf_clear() #0
  %c = call x86_watcallcc addrspace(5) i32 @asm_ax_cf_set() #1
  %d = call x86_watcallcc addrspace(5) i32 @asm_ax_cf_clear() #1
  %seed = call i16 asm sideeffect "movw $$0x1234, $0", "={bx}"()
  %e = call x86_watcallcc addrspace(5) i16 @asm_exact_ax(i16 %seed) #2
  %after = call i16 asm sideeffect "movw $1, $0", "={ax},{bx}"(i16 %seed)
  %x = xor i1 %b, true
  %eqc = icmp eq i32 %c, 131071
  %eqd = icmp eq i32 %d, 65535
  %ab = and i1 %a, %x
  %cd = and i1 %eqc, %eqd
  %eqe = icmp eq i16 %e, 4661
  %eqa = icmp eq i16 %after, 4660
  %ef = and i1 %eqe, %eqa
  %abcd = and i1 %ab, %cd
  %ok = and i1 %abcd, %ef
  %ret = zext i1 %ok to i16
  ret i16 %ret
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_cf"="bool" }
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_cf"="axcf" }
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="bx" "watcom_modify_exact"="ax" }
attributes #3 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="di,es" "watcom_value_regs"="bx,es" "watcom_modify_exact"="bx" }
attributes #4 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="bx" }
attributes #5 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ax" "watcom_value_cf"="bool" }
attributes #6 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="ax" "watcom_modify_exact"="" }
attributes #7 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="" "watcom_value_cf"="bool" }
