; SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
bits 16
cpu 8086
org 0x100

%define COM1 0x03F8
%define COM1_LCR 0x03FB
%define COM1_MCR 0x03FC
%define COM1_LSR 0x03FD

global _start

_start:
	pushf
	pop ax
	mov [cs:caller_flags], ax
	mov [cs:caller_sp], sp
	mov ax, ss
	mov [cs:caller_ss], ax
	mov ax, ds
	mov [cs:caller_ds], ax
	mov ax, es
	mov [cs:caller_es], ax

	in al, 0x21
	mov [cs:pic_master_mask], al
	in al, 0xA1
	mov [cs:pic_slave_mask], al
	cli
	mov al, 0xFF
	out 0x21, al
	out 0xA1, al

	call serial_init

	; Read INT 2Fh's offset:segment pair from the IVT at 0000:00BC.
	xor ax, ax
	mov es, ax
	mov bx, 0x00BC
	mov ax, [es:bx]
	mov [cs:int2f_vector], ax
	mov ax, [es:bx + 2]
	mov [cs:int2f_vector + 2], ax
	mov ax, [cs:caller_es]
	mov es, ax

	mov si, text_begin
	call serial_text

	mov ax, 0xFFD2
	call run_one
	call emit_result
	mov ax, 0xFFD4
	call run_one
	call emit_result
	mov ax, 0xFFD6
	call run_one
	call emit_result
	mov ax, 0xFFDA
	call run_one
	call emit_result
	mov ax, 0xFFCE
	call run_one
	call emit_result
	mov ax, 0xFFCC
	call run_one
	call emit_result
	mov ax, 0xFFC8
	call run_one
	call emit_result
	mov ax, 0xFFC0
	call run_one
	call emit_result
	mov ax, 0xFFB0
	call run_one
	call emit_result
	mov ax, 0xFF90
	call run_one
	call emit_result
	mov ax, 0xFF50
	call run_one
	call emit_result
	mov ax, 0xFED0
	call run_one
	call emit_result

	mov si, text_done
	call serial_text

	; Return DOS's caller environment to the state it had before the probe.
	cli
	mov ax, [cs:caller_ss]
	mov ss, ax
	mov sp, [cs:caller_sp]
	mov ax, [cs:caller_ds]
	mov ds, ax
	mov ax, [cs:caller_es]
	mov es, ax
	mov al, [cs:pic_master_mask]
	out 0x21, al
	mov al, [cs:pic_slave_mask]
	out 0xA1, al
	push word [cs:caller_flags]
	popf
	int 0x20

; AX is the requested handler-entry SP. Save the caller return stack, switch
; back to the PSP stack segment, and reserve six words for IP:CS:FLAGS.
run_one:
	mov [cs:run_return_sp], sp
	mov [cs:requested_handler_sp], ax
	cli
	mov ax, [cs:caller_ss]
	mov ss, ax
	mov ax, [cs:requested_handler_sp]
	add ax, 6
	mov sp, ax

	; Load the same GPR/segment inputs as ChickenDOS's AX=1200h probe.
	mov ax, [cs:caller_ds]
	mov ds, ax
	mov ax, 0xE5E5
	mov es, ax
	mov bx, 0xB1B1
	mov cx, 0xC1C1
	mov dx, 0xD1D1
	mov si, 0x5151
	mov di, 0xD7D7
	mov bp, 0xB9B9

	; The IRET frame carries unmasked 0x0243, while live entry FLAGS use
	; 0x0043 with IF and TF clear. MOV, PUSH and JMP leave FLAGS unchanged.
	mov ax, 0x0243
	push ax
	push cs
	mov ax, .returned
	push ax
	mov [cs:handler_entry_sp], sp
	mov ax, 0x0043
	push ax
	popf
	mov ax, 0x1200
	jmp far [cs:int2f_vector]

.returned:
	; Capture the vector handler's IRET FLAGS before any flag-changing work.
	pushf
	pop word [cs:return_flags]
	cli
	mov ax, [cs:caller_ss]
	mov ss, ax
	mov sp, [cs:run_return_sp]
	mov ax, [cs:caller_ds]
	mov ds, ax
	mov ax, [cs:caller_es]
	mov es, ax
	push word [cs:caller_flags]
	popf
	ret

emit_result:
	mov si, text_sp
	call serial_text
	mov ax, [cs:handler_entry_sp]
	call serial_hex16
	mov si, text_flags
	call serial_text
	mov ax, [cs:return_flags]
	and ax, 0x08D5
	call serial_hex16
	mov al, 13
	call serial_putc
	mov al, 10
	call serial_putc
	ret

serial_init:
	mov dx, COM1_LCR
	mov al, 0x80
	out dx, al
	mov dx, COM1
	mov al, 0x01
	out dx, al
	mov dx, COM1 + 1
	xor al, al
	out dx, al
	mov dx, COM1_LCR
	mov al, 0x03
	out dx, al
	mov dx, COM1 + 1
	xor al, al
	out dx, al
	mov dx, COM1_MCR
	mov al, 0x03
	out dx, al
	ret

serial_putc:
	push ax
	push bx
	push dx
	mov bl, al
	mov dx, COM1_LSR
.wait:
	in al, dx
	test al, 0x20
	jz .wait
	mov al, bl
	mov dx, COM1
	out dx, al
	pop dx
	pop bx
	pop ax
	ret

serial_text:
	push ax
	push si
.next:
	mov al, [cs:si]
	or al, al
	jz .done
	inc si
	call serial_putc
	jmp .next
.done:
	pop si
	pop ax
	ret

serial_hex16:
	push ax
	push bx
	push cx
	push dx
	mov bx, ax
	mov cl, 12
	mov dx, 4
.digit:
	mov ax, bx
	shr ax, cl
	and al, 0x0F
	cmp al, 10
	jb .decimal
	add al, 'A' - 10
	jmp .emit
.decimal:
	add al, '0'
.emit:
	call serial_putc
	sub cl, 4
	dec dx
	jnz .digit
	pop dx
	pop cx
	pop bx
	pop ax
	ret

text_begin: db 'ICRAW_BEGIN', 13, 10, 0
text_sp: db 'SP ', 0
text_flags: db ' FLAGS ', 0
text_done: db 'ICRAW_DONE', 13, 10, 0

caller_flags: dw 0
caller_sp: dw 0
caller_ss: dw 0
caller_ds: dw 0
caller_es: dw 0
pic_master_mask: db 0
pic_slave_mask: db 0
int2f_vector: dd 0
run_return_sp: dw 0
requested_handler_sp: dw 0
handler_entry_sp: dw 0
return_flags: dw 0
