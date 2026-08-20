; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -O2 -verify-machineinstrs < %s -o /dev/null
;
; AS4 is a normalized huge data pointer. Every semantic operation uses the
; 20-bit physical address while the ABI representation remains packed 16:16.

define ptr addrspace(4) @near_to_huge(ptr %p) #0 {
  %r = addrspacecast ptr %p to ptr addrspace(4)
  ret ptr addrspace(4) %r
}

define ptr addrspace(3) @far_to_huge_to_far(ptr addrspace(3) %p) #0 {
  %h = addrspacecast ptr addrspace(3) %p to ptr addrspace(4)
  %r = addrspacecast ptr addrspace(4) %h to ptr addrspace(3)
  ret ptr addrspace(3) %r
}

define ptr @huge_to_near(ptr addrspace(4) %p) #0 {
  %r = addrspacecast ptr addrspace(4) %p to ptr
  ret ptr %r
}

define ptr addrspace(4) @huge_gep(ptr addrspace(4) %p, i32 %n) #0 {
  %r = getelementptr i8, ptr addrspace(4) %p, i32 %n
  ret ptr addrspace(4) %r
}

define ptr addrspace(4) @huge_gep_negative(ptr addrspace(4) %p) #0 {
  %r = getelementptr i8, ptr addrspace(4) %p, i32 -17
  ret ptr addrspace(4) %r
}

%pair = type { i16, [7 x i32] }
define ptr addrspace(4) @huge_struct_gep(ptr addrspace(4) %p, i16 %n) #0 {
  %r = getelementptr %pair, ptr addrspace(4) %p, i16 %n, i32 1, i16 5
  ret ptr addrspace(4) %r
}

define i32 @huge_to_linear(ptr addrspace(4) %p) #0 {
  %r = ptrtoint ptr addrspace(4) %p to i32
  ret i32 %r
}

define ptr addrspace(4) @linear_to_huge(i32 %p) #0 {
  %r = inttoptr i32 %p to ptr addrspace(4)
  ret ptr addrspace(4) %r
}

define i1 @huge_equal_aliases(ptr addrspace(4) %a,
                              ptr addrspace(4) %b) #0 {
  %r = icmp eq ptr addrspace(4) %a, %b
  ret i1 %r
}

define i1 @huge_order(ptr addrspace(4) %a, ptr addrspace(4) %b) #0 {
  %r = icmp ult ptr addrspace(4) %a, %b
  ret i1 %r
}

define i32 @huge_difference(ptr addrspace(4) %a,
                            ptr addrspace(4) %b) #0 {
  %ai = ptrtoint ptr addrspace(4) %a to i32
  %bi = ptrtoint ptr addrspace(4) %b to i32
  %r = sub i32 %ai, %bi
  ret i32 %r
}

define i8 @load_huge_i8(ptr addrspace(4) %p) #0 {
  %r = load i8, ptr addrspace(4) %p, align 1
  ret i8 %r
}

define i16 @load_huge_i16(ptr addrspace(4) %p) #0 {
  %r = load i16, ptr addrspace(4) %p, align 1
  ret i16 %r
}

define i32 @load_huge_i32(ptr addrspace(4) %p) #0 {
  %r = load i32, ptr addrspace(4) %p, align 1
  ret i32 %r
}

define void @store_huge_i8(ptr addrspace(4) %p, i8 %v) #0 {
  store i8 %v, ptr addrspace(4) %p, align 1
  ret void
}

define void @store_huge_i16(ptr addrspace(4) %p, i16 %v) #0 {
  store i16 %v, ptr addrspace(4) %p, align 1
  ret void
}

define void @store_huge_i32(ptr addrspace(4) %p, i32 %v) #0 {
  store i32 %v, ptr addrspace(4) %p, align 1
  ret void
}

declare void @foreign_huge(ptr addrspace(4))
define void @huge_call_boundary(ptr addrspace(4) %p) #0 {
  call void @foreign_huge(ptr addrspace(4) %p)
  ret void
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
