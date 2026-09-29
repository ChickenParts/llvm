; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -O=2 \
; RUN:   -stop-after=finalize-isel -verify-machineinstrs < %s | FileCheck %s --check-prefix=MIR

@volatile_high = global i8 0, align 1
@volatile_low = global i8 0, align 1
@volatile_byte = global i8 0, align 1

define i16 @pack_volatile_bytes() {
  %high = load volatile i8, ptr @volatile_high, align 1
  %low = load volatile i8, ptr @volatile_low, align 1
  %high.wide = zext i8 %high to i16
  %shifted = shl nuw i16 %high.wide, 8
  %low.wide = zext i8 %low to i16
  %packed = or disjoint i16 %shifted, %low.wide
  ret i16 %packed
}

; MIR-LABEL: name: pack_volatile_bytes
; MIR:       $al = MOV8rm
; MIR-SAME:  @volatile_high
; MIR-SAME:  :: (volatile{{.*}} load (s8) from @volatile_high
; MIR:       $al = MOV8rm
; MIR-SAME:  @volatile_low
; MIR-SAME:  :: (volatile{{.*}} load (s8) from @volatile_low

define i16 @zero_extend_volatile() {
  %value = load volatile i8, ptr @volatile_byte, align 1
  %wide = zext i8 %value to i16
  ret i16 %wide
}

; MIR-LABEL: name: zero_extend_volatile
; MIR:       $al = MOV8rm
; MIR-SAME:  @volatile_byte
; MIR-SAME:  :: (volatile{{.*}} load (s8) from @volatile_byte
; MIR:       $ah = MOV8ri 0

define i16 @sign_extend_volatile() {
  %value = load volatile i8, ptr @volatile_byte, align 1
  %wide = sext i8 %value to i16
  ret i16 %wide
}

; MIR-LABEL: name: sign_extend_volatile
; MIR:       $al = MOV8rm
; MIR-SAME:  @volatile_byte
; MIR-SAME:  :: (volatile{{.*}} load (s8) from @volatile_byte
; MIR:       CBW
