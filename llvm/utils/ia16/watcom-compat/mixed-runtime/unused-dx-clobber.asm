bits 16
cpu 8086
section .text
global l_far_pointer_multiply_

; Deliberate ABI-violating control: return the correct target value, then
; destroy DX even though the scalar + far-pointer signature leaves it unused.
; The WCC caller must reject the resulting wrong live-value sum.
l_far_pointer_multiply_:
mov ax,0xdce4
mov dx,0xdead
ret
