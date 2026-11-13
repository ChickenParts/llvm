.text
.globl shared_muldf
.type shared_muldf,@function
shared_muldf:
  jmp (__muldf3@PLT,%pc)
.size shared_muldf, .-shared_muldf
.globl shared_divdf
.type shared_divdf,@function
shared_divdf:
  jmp (__divdf3@PLT,%pc)
.size shared_divdf, .-shared_divdf
.section .note.GNU-stack,"",@progbits
