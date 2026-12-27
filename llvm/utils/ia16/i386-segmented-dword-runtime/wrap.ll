; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
target triple = "ia16-pc-msdos"

; The existing raw IR offset-ring contract is deliberately exercised without
; any ordinary C object-access guarantee or volatile qualifier.
define i32 @wrap_load(ptr addrspace(2) %p) {
  %v = load i32, ptr addrspace(2) %p, align 2
  ret i32 %v
}

define void @wrap_store(ptr addrspace(2) %p, i32 %v) {
  store i32 %v, ptr addrspace(2) %p, align 2
  ret void
}
