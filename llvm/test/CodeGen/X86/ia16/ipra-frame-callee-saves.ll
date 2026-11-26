; RUN: llc -mtriple=ia16-pc-msdos -mcpu=8086 -target-abi=small -O2 -enable-ipra -print-after=reg-usage-propagation -filter-print-funcs=caller -verify-machineinstrs < %s 2>&1 | FileCheck %s --check-prefix=IPRA

target triple = "ia16-pc-msdos"

define internal fastcc i16 @framed(i16 %v) addrspace(1) noinline {
  %slot = alloca i16, align 2
  store volatile i16 %v, ptr %slot, align 2
  %result = load volatile i16, ptr %slot, align 2
  ret i16 %result
}

define dso_local x86_watcallcc i16 @caller(i16 %v) addrspace(1) {
  %caller_slot = alloca i16, align 2
  store volatile i16 %v, ptr %caller_slot, align 2
  %result = call fastcc addrspace(1) i16 @framed(i16 %v)
  %keep = load volatile i16, ptr %caller_slot, align 2
  %sum = add i16 %result, %keep
  ret i16 %sum
}

; The IA-16 frame lowering saves/restores BP directly in the prologue/epilogue,
; outside the finalized CSI list. IPRA must still report the saved BP aliases
; in this call mask after replacing the pre-IPRA mask.
; IPRA-LABEL: Machine code for function caller:
; IPRA: CALLpcrel16 @framed, <regmask $bh $bl $bp $bph $bpl $bx
