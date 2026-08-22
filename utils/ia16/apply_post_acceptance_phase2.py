#!/usr/bin/env python3
# A second push after workflow creation ensures GitHub evaluates the one-shot job.
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def replace_once(path: str, old: str, new: str) -> None:
    file = ROOT / path
    text = file.read_text()
    count = text.count(old)
    if count != 1:
        raise SystemExit(f"{path}: expected one exact match, found {count}")
    file.write_text(text.replace(old, new, 1))


replace_once(
    "llvm/lib/Target/X86/X86Subtarget.h",
    """  /// Enable the MachineScheduler pass for all X86 subtargets.
  bool enableMachineScheduler() const override { return true; }
""",
    """  /// IA-16 has only four byte-capable registers, all overlapping their
  /// 16-bit parents. The generic pre-RA pressure scheduler assumes a regular
  /// pressure-set hierarchy and can underflow while tracking this overlap.
  /// Keep the SelectionDAG source scheduler for real IA-16 targets; retain the
  /// MachineScheduler for ordinary 32/64-bit X86 and .code16gcc.
  bool enableMachineScheduler() const override { return !isIA16(); }
""",
)

replace_once(
    "llvm/lib/Target/X86/X86InstrControl.td",
    """  def RET16  : I   <0xC3, RawFrm, (outs), (ins),
                    \"ret{w}\", []>, OpSize16;
""",
    """  def RET16  : I   <0xC3, RawFrm, (outs), (ins variable_ops),
                    \"ret{w}\", []>, OpSize16;
""",
)
replace_once(
    "llvm/lib/Target/X86/X86InstrControl.td",
    """  def RETI16 : Ii16<0xC2, RawFrm, (outs), (ins i16imm:$amt),
                    \"ret{w}\\t$amt\", []>, OpSize16;
""",
    """  def RETI16 : Ii16<0xC2, RawFrm, (outs),
                    (ins i16imm:$amt, variable_ops),
                    \"ret{w}\\t$amt\", []>, OpSize16;
""",
)
replace_once(
    "llvm/lib/Target/X86/X86InstrControl.td",
    """  def LRET16 : I   <0xCB, RawFrm, (outs), (ins),
                    \"{l}ret{w|f}\", []>, OpSize16;
""",
    """  def LRET16 : I   <0xCB, RawFrm, (outs), (ins variable_ops),
                    \"{l}ret{w|f}\", []>, OpSize16;
""",
)
replace_once(
    "llvm/lib/Target/X86/X86InstrControl.td",
    """  def LRETI16 : Ii16<0xCA, RawFrm, (outs), (ins i16imm:$amt),
                     \"{l}ret{w|f}\\t$amt\", []>, OpSize16;
""",
    """  def LRETI16 : Ii16<0xCA, RawFrm, (outs),
                     (ins i16imm:$amt, variable_ops),
                     \"{l}ret{w|f}\\t$amt\", []>, OpSize16;
""",
)

runner = ROOT / "llvm/utils/ia16/run-acceptance.py"
runner_text = runner.read_text()
needle = """    \"llvm-config\",
    \"lld\",
    \"FileCheck\",
)"""
replacement = """    \"llvm-config\",
    \"ld.lld\",
    \"FileCheck\",
)"""
if runner_text.count(needle) != 1:
    raise SystemExit(
        f"llvm/utils/ia16/run-acceptance.py: expected one lld target block, "
        f"found {runner_text.count(needle)}"
    )
runner.write_text(runner_text.replace(needle, replacement, 1))

return_test = ROOT / "llvm/test/CodeGen/X86/ia16/return-register-operands.ll"
if return_test.exists():
    raise SystemExit(f"{return_test}: already exists")
return_test.write_text(
    """; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O0 \\
; RUN:   -verify-machineinstrs < %s -o /dev/null
; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O2 \\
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

attributes #0 = { \"target-cpu\"=\"8086\" \"target-features\"=\"+16bit-mode,-32bit-mode,-64bit-mode\" }
"""
)

print("IA-16 scheduler, return, and cold-build fixes applied")
