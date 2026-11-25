; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
%ifdef WIDE
cpu 386
%else
cpu 8086
%endif
section .text
global _start
extern compact, ax_flags, discarded, used, escaped, segment_preserved
_start:
 cli
 mov al,0xff
 out 0x21,al
 out 0xa1,al
 mov ax,0x2000
 mov ss,ax
 mov sp,0xff00
 xor ax,ax
 mov es,ax
 mov word [es:0x180],bios_compact
 mov word [es:0x184],bios_full
 mov word [es:0x188],bios_ax_flags
 mov ax,cs
 mov [es:0x182],ax
 mov [es:0x186],ax
 mov [es:0x18a],ax
 mov word [cs:expected_if],0
.run:
 mov ax,0x3000
 mov ds,ax
 mov ax,0x4000
 mov es,ax
%ifdef WIDE
 mov ebx,0x2121b1b1
 mov esi,0x31315151
 mov edi,0x4141d1d1
 mov ebp,0x5151b2b2
%endif
 mov bx,0xb1b1
 mov si,0x5151
 mov di,0xd1d1
 mov bp,0xb2b2
 mov ax,0x0207
 push ax
 mov ax,0x0e41
 push ax
 call compact
 pushf
 pop ax
 add sp,4
 call check_preserved
 ; The AX+FLAGS form returns AX in AX and the pre-CLD FLAGS word in DX.
 mov word [cs:expected_cf],1
%ifdef WIDE
 mov eax,0xaaaa1234
 mov edx,0xa4a4cccc
%else
 mov ax,0x1234
%endif
 push ax
 call ax_flags
 add sp,2
 cmp ax,0x2468
 jne fail
 mov ax,dx
 and ax,0x401
 mov dx,[cs:expected_cf]
 or dx,0x400
 cmp ax,dx
 jne fail
 pushf
 pop ax
 call check_preserved

 mov word [cs:expected_cf],0
%ifdef WIDE
 mov eax,0xbbbb1234
 mov edx,0xb4b4cccc
%else
 mov ax,0x1234
%endif
 push ax
 call ax_flags
 add sp,2
 cmp ax,0x1357
 jne fail
 mov ax,dx
 and ax,0x401
 mov dx,[cs:expected_cf]
 or dx,0x400
 cmp ax,dx
 jne fail
 pushf
 pop ax
 call check_preserved
%ifdef WIDE
 jmp .after_calls
%endif
 call discarded
 pushf
 pop ax
 call check_preserved
 call segment_preserved
 cmp ax,1
 jne fail
 pushf
 pop ax
 call check_preserved
 call used
 cmp ax,1
 jne fail
 pushf
 pop ax
 call check_preserved
 ; An escaping frame is addressed through DS, while the stack stays foreign.
 push cs
 pop ds
%ifdef DATA_FAR
 push cs
%endif
 mov ax,frame
 push ax
 call escaped
 pushf
 pop ax
%ifdef DATA_FAR
 add sp,4
%else
 add sp,2
%endif
 push ax
 mov ax,ds
 mov dx,cs
 cmp ax,dx
 jne fail
 mov ax,0x3000
 mov ds,ax
 pop ax
 call check_preserved
 cmp word [cs:frame],0x1111
 jne fail
 cmp word [cs:frame+2],0x2222
 jne fail
 cmp word [cs:frame+4],0x3333
 jne fail
 cmp word [cs:frame+6],0x4444
 jne fail
 cmp word [cs:frame+8],0x5555
 jne fail
 cmp word [cs:frame+10],0x6666
 jne fail
 cmp word [cs:frame+12],0x7777
 jne fail
 cmp word [cs:frame+14],0x8888
 jne fail
 cmp word [cs:frame+16],0x9999
 jne fail
 mov ax,[cs:frame+18]
 and ax,0x601
 mov dx,[cs:expected_if]
 or dx,0x401
 cmp ax,dx
 jne fail
.after_calls:
 cmp word [cs:expected_if],0
 jne success
 mov word [cs:frame],0x0e41
 mov word [cs:frame+2],0x0207
 mov word [cs:frame+4],0
 mov word [cs:frame+6],0
 mov word [cs:frame+8],0
 mov word [cs:frame+10],0
 mov word [cs:frame+12],0
 mov word [cs:frame+14],0
 mov word [cs:frame+16],0
 mov word [cs:expected_if],0x200
 sti
 jmp .run
success:
 cli
%ifdef WIDE
 cmp word [cs:calls],6
%else
 cmp word [cs:calls],14
%endif
 jne fail
 mov al,0x10
 out 0xf4,al
 hlt
check_preserved:
 ; AX is FLAGS captured immediately following the call.
 and ax,0x600
 cmp ax,[cs:expected_if]
 jne fail
%ifdef WIDE
 cmp ebx,0x2121b1b1
 jne fail
 cmp esi,0x31315151
 jne fail
 cmp edi,0x4141d1d1
 jne fail
 cmp ebp,0x5151b2b2
 jne fail
%endif
 cmp bx,0xb1b1
 jne fail
 cmp si,0x5151
 jne fail
 cmp di,0xd1d1
 jne fail
 cmp bp,0xb2b2
 jne fail
 cmp sp,0xfefe ; includes this helper's return address
 jne fail
 mov ax,ds
 cmp ax,0x3000
 jne fail
 mov ax,es
%ifndef DATA_FAR
 cmp ax,0x4000
 jne fail
%endif
 mov ax,ss
 cmp ax,0x2000
 jne fail
 ret
bios_full:
 cmp cx,0
 jne fail
 cmp dx,0
 jne fail
 cmp si,0
 jne fail
 cmp di,0
 jne fail
 cmp bp,0
 jne fail
 push ax
 mov ax,ds
 test ax,ax
 jne fail
 mov ax,es
 test ax,ax
 jne fail
 pop ax
bios_compact:
 cmp ax,0x0e41
 jne fail
 cmp bx,0x0207
 jne fail
 push bp
 mov bp,sp
 mov ax,[ss:bp+6]
 and ax,0x200
 cmp ax,[cs:expected_if]
 jne fail
 or word [ss:bp+6],0x401 ; returned CF and DF set; wrapper must clear live DF
 pop bp
 inc word [cs:calls]
 mov ax,0x8888
 mov ds,ax
 mov ax,0x9999
 mov es,ax
%ifdef WIDE
 mov eax,0xa1a11111
 mov ebx,0xa2a22222
 mov ecx,0xa3a33333
 mov edx,0xa4a44444
 mov esi,0xa5a55555
 mov edi,0xa6a66666
 mov ebp,0xa7a77777
%endif
 mov ax,0x1111
 mov bx,0x2222
 mov cx,0x3333
 mov dx,0x4444
 mov si,0x5555
 mov di,0x6666
 mov bp,0x7777 ; historical scrolling BIOS clobber
 iret
bios_ax_flags:
 cmp ax,0x1234
 jne fail
 push bp
 mov bp,sp
 cmp word [cs:expected_cf],0
 je .clear_cf
 or word [ss:bp+6],0x001
 jmp short .flags_ready
.clear_cf:
 and word [ss:bp+6],0xfffe
.flags_ready:
 or word [ss:bp+6],0x400 ; return DF set so the wrapper must clear live DF
 pop bp
 inc word [cs:calls]
 mov ax,0x8888
 mov ds,ax
 mov ax,0x9999
 mov es,ax
%ifdef WIDE
 mov eax,0xa1a11111
 mov ebx,0xa2a22222
 mov ecx,0xa3a33333
 mov edx,0xa4a44444
 mov esi,0xa5a55555
 mov edi,0xa6a66666
 mov ebp,0xa7a77777
%endif
 cmp word [cs:expected_cf],0
 je .return_clear
 mov ax,0x2468
 iret
.return_clear:
 mov ax,0x1357
 iret
fail:
 cli
 mov al,0x20
 out 0xf4,al
 hlt
section .data
expected_if: dw 0
expected_cf: dw 0
calls: dw 0
frame: dw 0x0e41,0x0207,0,0,0,0,0,0,0,0
