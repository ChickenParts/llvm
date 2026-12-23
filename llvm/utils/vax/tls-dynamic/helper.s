.text
.globl __vax_read_tp
.hidden __vax_read_tp
.type __vax_read_tp,@function
__vax_read_tp:
 movl current_tp@GOT32, %r0
 rsb
