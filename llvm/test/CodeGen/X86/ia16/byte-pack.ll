; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O=2 -verify-machineinstrs < %s | FileCheck %s
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O=2 -stop-after=finalize-isel -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIR
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O=0 -verify-machineinstrs < %s -o /dev/null
;
; A byte shifted into the high half of a word is already a subregister value.
; Pack the bytes directly into the return register instead of extending and
; shifting a word.  The high byte of an i8 argument's stack slot is undefined.

define i16 @pack_bytes(i8 %high, i8 %low) #0 {
entry:
  %h = zext i8 %high to i16
  %hs = shl nuw i16 %h, 8
  %l = zext i8 %low to i16
  %r = or disjoint i16 %hs, %l
  ret i16 %r
}

; CHECK-LABEL: pack_bytes:
; CHECK:       movb{{[ \t]+}}6(%bp), %al
; CHECK:       movb{{[ \t]+}}4(%bp), %cl
; CHECK:       movb{{[ \t]+}}%cl, %ah
; CHECK-NOT:   shl
; CHECK-NOT:   orw

define i16 @pack_plain_bytes(i8 %high, i8 %low) #0 {
entry:
  %h = zext i8 %high to i16
  %hs = shl nuw i16 %h, 8
  %l = zext i8 %low to i16
  %r = or i16 %hs, %l
  ret i16 %r
}

; CHECK-LABEL: pack_plain_bytes:
; CHECK:       movb{{[ \t]+}}6(%bp), %al
; CHECK:       movb{{[ \t]+}}4(%bp), %cl
; CHECK:       movb{{[ \t]+}}%cl, %ah
; CHECK-NOT:   shl
; CHECK-NOT:   orw

define i16 @page_color(i8 %page) #0 {
entry:
  %p = zext i8 %page to i16
  %ps = shl nuw i16 %p, 8
  %r = or disjoint i16 %ps, 7
  ret i16 %r
}

; CHECK-LABEL: page_color:
; CHECK:       movb{{[ \t]+}}$7, %al
; CHECK:       movb{{[ \t]+}}4(%bp), %cl
; CHECK:       movb{{[ \t]+}}%cl, %ah
; CHECK-NOT:   shl
; CHECK-NOT:   orw

define i16 @pack_registers(i16 %high, i16 %low) #0 {
entry:
  %hb = trunc i16 %high to i8
  %lb = trunc i16 %low to i8
  %h = zext i8 %hb to i16
  %hs = shl nuw i16 %h, 8
  %l = zext i8 %lb to i16
  %r = or disjoint i16 %hs, %l
  ret i16 %r
}

; CHECK-LABEL: pack_registers:
; Word arguments use a separate ABI-boundary path from already-live byte values.
; CHECK:       shlw
; CHECK:       orw

; The low word's high byte is observable here. Do not apply byte packing to
; an arbitrary word just because the other operand is shifted by eight.
define i16 @keep_full_low_word(i16 %high, i16 %low) #0 {
entry:
  %hs = shl i16 %high, 8
  %r = or i16 %hs, %low
  ret i16 %r
}

; CHECK-LABEL: keep_full_low_word:
; CHECK:       shlw
; CHECK:       orw

define i16 @pack_memory(ptr %highp, ptr %lowp) #0 {
entry:
  %high = load i8, ptr %highp, align 1
  %low = load i8, ptr %lowp, align 1
  %h = zext i8 %high to i16
  %hs = shl nuw i16 %h, 8
  %l = zext i8 %low to i16
  %r = or disjoint i16 %hs, %l
  ret i16 %r
}

; CHECK-LABEL: pack_memory:
; CHECK:       movb{{[ \t]+}}{{.*}}, %al
; CHECK:       movb{{[ \t]+}}{{.*}}, %cl
; CHECK:       movb{{[ \t]+}}%cl, %ah
; CHECK-NOT:   shl
; CHECK-NOT:   orw

; A volatile 16-bit source must remain a word access even though only its low
; byte contributes after the shift.
define i16 @volatile_word_high(ptr %wordp) #0 {
entry:
  %word = load volatile i16, ptr %wordp, align 1
  %high = shl i16 %word, 8
  %result = or disjoint i16 %high, 7
  ret i16 %result
}

; CHECK-LABEL: volatile_word_high:
; CHECK-NOT:   movb{{.*}}(%
; CHECK:       movw{{[ \t]+}}{{[(]}}%{{[a-z]+}}{{[)]}}, %{{[a-z]+}}
; CHECK-NOT:   movb{{.*}}(%

; The arithmetic results remain live for the stores as well as the returned
; value. Packing must use their byte subregisters without clobbering the other
; use or relying on the unused half of either argument slot.
define i16 @pack_live_registers(i8 %high, i8 %low, ptr %observed) #0 {
entry:
  %h = xor i8 %high, -91
  %l = add i8 %low, 61
  store i8 %h, ptr %observed, align 1
  %next = getelementptr i8, ptr %observed, i16 1
  store i8 %l, ptr %next, align 1
  %hz = zext i8 %h to i16
  %hs = shl nuw i16 %hz, 8
  %lz = zext i8 %l to i16
  %packed = or disjoint i16 %hs, %lz
  ret i16 %packed
}

; CHECK-LABEL: pack_live_registers:
; CHECK-DAG:   movb{{[ \t]+}}{{.*}}, %ah
; CHECK-DAG:   movb{{[ \t]+}}{{.*}}, %al
; CHECK-NOT:   shl
; CHECK-NOT:   orw

; MIR-LABEL: name:            pack_bytes
; MIR:       INSERT_SUBREG
; MIR-SAME:  sub_8bit
; MIR:       INSERT_SUBREG
; MIR-SAME:  sub_8bit_hi

attributes #0 = { minsize optsize "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
