.text
.globl _start, done
_start:
 movl $0x100000, %sp
 movl $0x12345678, %r6
 movl $1, %r10
 calls $0, vax_builtins_smoke
 cmpl %r0, $0
 bneq done
 cmpl %r6, $0x12345678
 bneq done
movab 0(%sp), %r1
cmpl %r1, $0x100000
 bneq done
 movl $0x600dcafe, %r10
done:
 brb done
