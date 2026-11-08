; This position-independent far function runs at low CS=2200. Its incoming
; canonical huge pointer 221f:0000 denotes CS:01f0, where the loader puts a
; sentinel. The conversion must preserve that byte, not just its offset.
target triple = "ia16-pc-msdos"

define i16 @huge_probe(ptr addrspace(4) %p) addrspace(6) section ".huge_probe" {
  %q = addrspacecast ptr addrspace(4) %p to ptr addrspace(7)
  %v = load volatile i16, ptr addrspace(7) %q, align 1
  ret i16 %v
}
