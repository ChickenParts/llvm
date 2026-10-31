.section __TEXT,__text
.globl _start
_start:
  move.l #0, %d1
  move.l #152, %d0
  trap #4
  bcs .Lfail
  tst.l %d0
  bne .Lfail
  move.l #1, %d1
  move.l #152, %d0
  trap #4
  bcs .Lfail
  tst.l %d0
  bne .Lfail
  move.l #-7, %d1
  move.l #152, %d0
  trap #4
  bcs .Lfail
  add.l #1, %d0
  tst.l %d0
  bne .Lfail
  move.l #0, %d1
  move.l #152, %d0
  trap #4
  bcs .Lfail
  add.l #1, %d0
  tst.l %d0
  bne .Lfail
  move.l #0, %d1
  move.l #152, %d0
  trap #4
  bcs .Lfail
  tst.l %d0
  bne .Lfail
  move.l #0, %d1
  bra .Lexit
.Lfail:
  move.l #1, %d1
.Lexit:
  move.l #1, %d0
  trap #4
  illegal
