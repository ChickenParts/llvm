# Standalone QEMU virt fixture. Assemble the three split files separately.
# Each function has 33 distinct byte-offset slots, requiring separate tables.
#--- start.s
.text
.globl _start
_start:
 move.l #0x7fff00,%sp
 jsr f0
 move.l %d0,(0x700000)
 jsr f1
 move.l %d0,(0x700004)
1: bra 1b
#--- a.s
.text
.globl f0
f0:
 lea (_GLOBAL_OFFSET_TABLE_@GOTPCREL,%pc),%a5
 move.l (target0@GOTOFF,%a5),%d0
 rts
.byte target0@GOTOFF
.set target0,0x11223344
.altmacro
.macro entry n
.byte a\n@GOTOFF
.set a\n,0x11110000+\n
.endm
.set n,0
.rept 32
entry %n
.set n,n+1
.endr
#--- b.s
.text
.globl f1
f1:
 lea (_GLOBAL_OFFSET_TABLE_@GOTPCREL,%pc),%a5
 move.l (target1@GOTOFF,%a5),%d0
 rts
.byte target1@GOTOFF
.set target1,0x55667788
.altmacro
.macro entry n
.byte b\n@GOTOFF
.set b\n,0x22220000+\n
.endm
.set n,0
.rept 32
entry %n
.set n,n+1
.endr
