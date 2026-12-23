.text
.globl _start, done, __vax_read_tp, migrate
.hidden __vax_read_tp
__vax_read_tp:
 movl current_tp, %r0
 rsb

migrate:
 .word 0
 movl $0x60000, current_tp
 ret

_start:
 movl $0x100000, %sp
 movl $0x12345678, %r6
 movl $0x40000, current_tp
 movl $1, %r10
 calls $0, read_initial
 cmpl %r0, $26
 beql .Lcheck1
 jmp done
.Lcheck1:
 movl $2, %r10
 calls $0, address_initial
 cmpl %r0, expected_initial
 beql .Lcheck2
 jmp done
.Lcheck2:
 movl $3, %r10
 calls $0, address_external
 cmpl %r0, expected_external
 beql .Lcheck3
 jmp done
.Lcheck3:
 movl $4, %r10
 calls $0, address_distant
 cmpl %r0, expected_distant
 beql .Lcheck4
 jmp done
.Lcheck4:
 movl $5, %r10
 pushl $11
 calls $1, change
 calls $0, read_distant
 cmpl %r0, $12
 beql .Lcheck5
 jmp done
.Lcheck5:
 movl $6, %r10
 pushl $5
 pushl $4
 pushl $3
 pushl $2
 pushl $1
 calls $5, live
 cmpl %r0, $66
 beql .Lcheck6
 jmp done
.Lcheck6:
 movl $7, %r10
 calls $0, across_switch
 cmpl %r0, $33
 beql .Lcheck7
 jmp done
.Lcheck7:
 movl $8, %r10
 cmpl %r6, $0x12345678
 beql .Lcheck8
 jmp done
.Lcheck8:
 cmpl %sp, $0x100000
 beql .Lcheck9
 jmp done
.Lcheck9:
 movl $0x600dcafe, %r10
done:
 brb done

.data
.globl expected_initial, expected_external, expected_distant
current_tp: .long 0
expected_initial: .long 0
expected_external: .long 0
expected_distant: .long 0
