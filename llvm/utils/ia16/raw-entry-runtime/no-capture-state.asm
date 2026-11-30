bits 16

global check_entry_state

section .text
check_entry_state:
  mov ax, cs
  cmp ax, TEST_EXPECTED_CS
  jne .fail
  mov ax, ds
  test ax, ax
  jne .fail
  mov ax, es
  test ax, ax
  jne .fail
  mov ax, ss
  test ax, ax
  jne .fail
  mov ax, sp
  cmp ax, 0x6e00
  jb .fail
  cmp ax, 0x7000
  jae .fail
  mov ax, 1
  ret

.fail:
  xor ax, ax
  ret
