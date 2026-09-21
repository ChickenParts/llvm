.text
.globl _start, done
_start:
 movl $0x100000, %sp
 movl $0x12345678, %r6
 movl $1, %r10
 pushl $9
 pushl $23
 calls $2, subtract
 cmpl %r0, $14
 bneq done
 movl $2, %r10
 pushl $21
 calls $1, twocalls
 cmpl %r0, $58
 bneq done
 cmpl %r6, $0x12345678
 bneq done
 movl $3, %r10
 pushl $9
 pushl $23
 pushal callee
 calls $3, indirect
 cmpl %r0, $32
 bneq done
 movl $4, %r10
 movl $25, 0x2000
 pushl $0x2000
 calls $1, memory
 cmpl %r0, $42
 bneq done
 cmpl 0x2000, $42
 bneq done
 movl $5, %r10
 cmpl %sp, $0x100000
 bneq done
 movl $0x600dcafe, %r10
done:
 brb done
