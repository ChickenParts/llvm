bits 16
cpu 8086
section .start
global _start
extern l_driver,w_driver,l_pressure,w_pressure,l_reg_pressure
_start:
cli
mov ax,cs
mov ds,ax
mov es,ax
mov ss,ax
mov sp,0xff00
mov si,0x1234
mov di,0x5678
mov bp,0x4567
call l_driver
or ax,ax
jnz value_fail
call l_pressure
or ax,ax
jnz value_fail
call l_reg_pressure
or ax,ax
jnz value_fail
call w_pressure
or ax,ax
jnz value_fail
call w_driver
%ifdef BAD_VALUE
inc ax
%endif
or ax,ax
jnz value_fail
%ifdef BAD_REGISTER
xor si,si
%endif
cmp si,0x1234
jne reg_fail
cmp di,0x5678
jne reg_fail
cmp bp,0x4567
jne reg_fail
%ifdef BAD_STACK
sub sp,2
%endif
cmp sp,0xff00
jne stack_fail
mov al,0x10
jmp exit
value_fail: mov al,0x21
jmp exit
reg_fail: mov al,0x22
jmp exit
stack_fail: mov al,0x23
exit: out 0xf4,al
hlt
jmp exit
