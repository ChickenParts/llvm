; RUN: llc -mtriple=m68k-unknown-linux-gnu -mcpu=M68000 -O0 \
; RUN:   -stop-after=finalize-isel < %s | FileCheck %s --check-prefix=ISEL

; An A-register value used as a logical source must be copied to a data
; register before AND selection.
define i32 @and_address_register_source(i32 %mask) {
entry:
  %address_value = call i32 asm sideeffect "move.l #1, $0", "=a"()
  %result = and i32 %address_value, %mask
  ret i32 %result
}

; ISEL-LABEL: name: and_address_register_source
; ISEL: INLINEASM &"move.l #1, $0", sideeffect attdialect, regdef:AR32, def %[[AR:[0-9]+]]
; ISEL: %[[DATA:[0-9]+]]:dr32 = COPY %[[AR]]
; ISEL: %[[RESULT:[0-9]+]]:dr32 = AND32dd
