.text
.globl _start, done
_start:
 movl $0x180000, %sp
 movl $0x12345678, %r6
 calls $0, migrate_back
 calls $0, probe
 movl %r0, %r10
done:
 brb done
