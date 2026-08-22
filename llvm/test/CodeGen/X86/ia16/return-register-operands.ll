; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \
; RUN:   -verify-machineinstrs < %s -o /dev/null
;
; X86ExpandPseudo copies all return-value registers from the variadic RET
; pseudo onto the selected concrete return opcode. Near/far and immediate-pop
; 16-bit returns must therefore remain variadic just like RET32 and RET64.

define i16 @near_ret16(i16 %x) #0 {
  ret i16 %x
}

define i32 @near_ret32(i32 %x) #0 {
  ret i32 %x
}

define x86_stdcall16cc i16 @near_ret16_pop(i16 %x) #0 {
  ret i16 %x
}

define cc 128 i16 @far_ret16(i16 %x) #0 {
  ret i16 %x
}

define cc 128 i32 @far_ret32(i32 %x) #0 {
  ret i32 %x
}

attributes #0 = { "target-cpu"="8086" "target-features"="+16bit-mode,-32bit-mode,-64bit-mode" }
