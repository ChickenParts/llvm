# RUN: llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym BASELINE=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym SHIFT_IMM=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym PUSH_IMM=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym IMUL_IMM=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym ENTER=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym LEAVE=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym PUSHA=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym POPA=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym INSB=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym OUTSB=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=8086 -filetype=obj -o /dev/null --defsym BOUND=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym ALL_186=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym ARPL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym CLTS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym LAR=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym LSL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym VERR=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym VERW=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym SGDT=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym SIDT=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym LGDT=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym LIDT=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym SMSW=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80186 -filetype=obj -o /dev/null --defsym LMSW=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym ALL_286=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym MOVL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym PUSHL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BSF=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BSR=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BT=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BTC=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BTR=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym BTS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym SHLD=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym SHRD=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym MOVZX=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym MOVSX=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym SETE=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym JECXZ=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym LFS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym LGS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym PUSH_FS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym POP_FS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym PUSH_GS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym POP_GS=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym ADDR32=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym CWDE=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym CDQ=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym INSL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym OUTSL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym PUSHAL=1 %s
# RUN: not llvm-mc -triple=ia16-none-elf -mcpu=80286 -filetype=obj -o /dev/null --defsym POPAL=1 %s
# RUN: llvm-mc -triple=ia16-none-elf -mcpu=80386 -filetype=obj -o /dev/null --defsym ALL_386=1 %s

.text
.ifdef BASELINE
movw %ax, %bx
.endif
.ifdef SHIFT_IMM
shlw $4, %ax
.endif
.ifdef PUSH_IMM
pushw $7
.endif
.ifdef IMUL_IMM
imulw $7, %ax, %bx
.endif
.ifdef ENTER
enter $8, $0
.endif
.ifdef LEAVE
leave
.endif
.ifdef PUSHA
pusha
.endif
.ifdef POPA
popa
.endif
.ifdef INSB
insb
.endif
.ifdef OUTSB
outsb
.endif
.ifdef BOUND
boundw %ax, (%bx)
.endif
.ifdef ARPL
arpl %ax, %bx
.endif
.ifdef CLTS
clts
.endif
.ifdef LAR
larw %ax, %bx
.endif
.ifdef LSL
lslw %ax, %bx
.endif
.ifdef VERR
verr %ax
.endif
.ifdef VERW
verw %ax
.endif
.ifdef SGDT
sgdt (%bx)
.endif
.ifdef SIDT
sidt (%bx)
.endif
.ifdef LGDT
lgdt (%bx)
.endif
.ifdef LIDT
lidt (%bx)
.endif
.ifdef SMSW
smsw %ax
.endif
.ifdef LMSW
lmsw %ax
.endif
.ifdef MOVL
movl %eax, %ebx
.endif
.ifdef PUSHL
pushl %eax
.endif
.ifdef BSF
bsfw %ax, %bx
.endif
.ifdef BSR
bsrw %ax, %bx
.endif
.ifdef BT
btw %ax, %bx
.endif
.ifdef BTC
btcw %ax, %bx
.endif
.ifdef BTR
btrw %ax, %bx
.endif
.ifdef BTS
btsw %ax, %bx
.endif
.ifdef SHLD
shldw $2, %ax, %bx
.endif
.ifdef SHRD
shrdw $2, %ax, %bx
.endif
.ifdef MOVZX
movzbw %al, %bx
.endif
.ifdef MOVSX
movsbw %al, %bx
.endif
.ifdef SETE
sete %al
.endif
.ifdef JECXZ
jecxz .Ljecxz
.Ljecxz:
.endif
.ifdef LFS
lfsw (%bx), %ax
.endif
.ifdef LGS
lgsw (%bx), %ax
.endif
.ifdef PUSH_FS
pushw %fs
.endif
.ifdef POP_FS
popw %fs
.endif
.ifdef PUSH_GS
pushw %gs
.endif
.ifdef POP_GS
popw %gs
.endif
.ifdef ADDR32
movw (%eax), %ax
.endif
.ifdef CWDE
cwtl
.endif
.ifdef CDQ
cltd
.endif
.ifdef INSL
insl
.endif
.ifdef OUTSL
outsl
.endif
.ifdef PUSHAL
pushal
.endif
.ifdef POPAL
popal
.endif

.ifdef ALL_186
shlw $4, %ax
pushw $7
imulw $7, %ax, %bx
enter $8, $0
leave
pusha
popa
insb
outsb
boundw %ax, (%bx)
.endif

.ifdef ALL_286
arpl %ax, %bx
clts
larw %ax, %bx
lslw %ax, %bx
verr %ax
verw %ax
sgdt (%bx)
sidt (%bx)
lgdt (%bx)
lidt (%bx)
smsw %ax
lmsw %ax
.endif

.ifdef ALL_386
movl %eax, %ebx
pushl %eax
bsfw %ax, %bx
bsrw %ax, %bx
btw %ax, %bx
btcw %ax, %bx
btrw %ax, %bx
btsw %ax, %bx
shldw $2, %ax, %bx
shrdw $2, %ax, %bx
movzbw %al, %bx
movsbw %al, %bx
sete %al
jecxz .L386
.L386:
lfsw (%bx), %ax
lgsw (%bx), %ax
pushw %fs
popw %fs
pushw %gs
popw %gs
movw (%eax), %ax
cwtl
cltd
insl
outsl
pushal
popal
.endif
