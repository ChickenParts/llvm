; RUN: llc -mtriple=ia16-none-elf -mcpu=80386 -filetype=null < %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=80486 -filetype=null < %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=80586 -filetype=null < %s

define i16 @identity(i16 %value) {
  ret i16 %value
}
