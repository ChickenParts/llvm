; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
target datalayout = "e-m:e-P1-p:16:16-p1:16:16-p2:16:16-p3:32:16-p4:32:16-p5:16:16-p6:32:16-i16:16:16-i32:16:32-A2-n8:16-S16"
@resident = global i16 0
declare x86_watcallcc ptr addrspace(3) @asm_roundtrip(ptr addrspace(3)) addrspace(5) #0
declare x86_watcallcc void @asm_change_ds() addrspace(5) #1
declare x86_watcallcc i1 @asm_ds_cf(ptr addrspace(3)) addrspace(5) #2
declare x86_watcallcc i1 @asm_ds_cf_clear(ptr addrspace(3)) addrspace(5) #2
define i16 @probe() addrspace(5) {
  %before = load volatile i16, ptr @resident
  %p = inttoptr i32 1073746484 to ptr addrspace(3)
  %r = call x86_watcallcc addrspace(5) ptr addrspace(3) @asm_roundtrip(ptr addrspace(3) %p) #0
  %raw = ptrtoint ptr addrspace(3) %r to i32
  call x86_watcallcc addrspace(5) void @asm_change_ds() #1
  %carry = call x86_watcallcc addrspace(5) i1 @asm_ds_cf(ptr addrspace(3) %p) #2
  %clear = call x86_watcallcc addrspace(5) i1 @asm_ds_cf_clear(ptr addrspace(3) %p) #2
  %after = load volatile i16, ptr @resident
  %a = icmp eq i16 %before, 27227
  %b = icmp eq i16 %after, 27227
  %c = icmp eq i32 %raw, 1342195047
  %ab = and i1 %a, %b
  %abc = and i1 %ab, %c
  %notclear = xor i1 %clear, true
  %flags = and i1 %carry, %notclear
  %ok = and i1 %abc, %flags
  %v = zext i1 %ok to i16
  ret i16 %v
}
attributes #0 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "watcom_value_regs"="bx,ds" }
attributes #1 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ds" }
attributes #2 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "watcom_value_cf"="bool" }

define x86_watcallcc i16 @callee_ds(ptr addrspace(3) %p, i16 %extra) addrspace(5) #3 {
  %raw = ptrtoint ptr addrspace(3) %p to i32
  %param_ok = icmp eq i32 %raw, 1073746484
  %global = load volatile i16, ptr @resident
  %global_ok = icmp eq i16 %global, 27227
  %extra_ok = icmp eq i16 %extra, 13107
  %both = and i1 %param_ok, %global_ok
  %ok = and i1 %both, %extra_ok
  %v = zext i1 %ok to i16
  ret i16 %v
}
attributes #3 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds,ax" "ia16-loadds" "ia16-loadds-segment"="__resident_segment" }

define x86_watcallcc i1 @callee_ds_cf(ptr addrspace(3) %p, i16 %flag) addrspace(5) #4 {
  %raw = ptrtoint ptr addrspace(3) %p to i32
  %param_ok = icmp eq i32 %raw, 1073746484
  %global = load volatile i16, ptr @resident
  %global_ok = icmp eq i16 %global, 27227
  %set = icmp ne i16 %flag, 0
  %both = and i1 %param_ok, %global_ok
  %ok = and i1 %both, %set
  ret i1 %ok
}
attributes #4 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds,ax" "watcom_value_cf"="bool" "ia16-loadds" "ia16-loadds-segment"="__resident_segment" }

define x86_watcallcc ptr addrspace(3) @result_ds() addrspace(5) #5 {
  %global = load volatile i16, ptr @resident
  %ok = icmp eq i16 %global, 27227
  %raw = select i1 %ok, i32 1342195047, i32 0
  %p = inttoptr i32 %raw to ptr addrspace(3)
  ret ptr addrspace(3) %p
}
attributes #5 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" "watcom_modify_exact"="bx,ds" }

define x86_watcallcc ptr addrspace(3) @result_ds_preserved(ptr addrspace(3) %p) addrspace(5) #6 {
  %global = load volatile i16, ptr @resident
  %ok = icmp eq i16 %global, 27227
  %step = select i1 %ok, i16 1, i16 2
  %next = getelementptr i8, ptr addrspace(3) %p, i16 %step
  ret ptr addrspace(3) %next
}
attributes #6 = { "no_caller_saved_registers" "watcom_aux" "watcom_parm_regs"="si,ds" "watcom_value_regs"="bx,ds" "watcom_modify_exact"="bx" "ia16-loadds" "ia16-loadds-segment"="__resident_segment" }

define x86_watcallcc ptr addrspace(3) @result_ds_resident() addrspace(5) #7 {
  ret ptr addrspace(3) inttoptr (i32 536888679 to ptr addrspace(3))
}
attributes #7 = { "no_caller_saved_registers" "watcom_aux" "watcom_value_regs"="bx,ds" "watcom_modify_exact"="bx" }

define x86_watcallcc void @callee_change_ds() addrspace(5) #8 {
  call void asm sideeffect "movw $0, %ds", "r,~{ds}"(i16 24576)
  ret void
}
attributes #8 = { "no_caller_saved_registers" "watcom_aux" "watcom_modify_exact"="ds" }
