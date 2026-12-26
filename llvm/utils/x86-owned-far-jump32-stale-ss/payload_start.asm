bits 32
section .text.start

global image_far_pointer
extern far_jump_entry

image_far_pointer:
    dd far_jump_entry
    dw 0x08
