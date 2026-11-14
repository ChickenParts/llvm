.text
.globl call_copy_leaf
.type call_copy_leaf,@function
call_copy_leaf:
 move.l 12(%sp), -(%sp)
 move.l 12(%sp), -(%sp)
 move.l 12(%sp), -(%sp)
 jsr copy_leaf
 adda.l #12, %sp
 rts
.size call_copy_leaf, .-call_copy_leaf
