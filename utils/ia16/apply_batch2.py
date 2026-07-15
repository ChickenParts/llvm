#!/usr/bin/env python3
"""Apply IA-16 batch 2: wide-return ABI and compiler-rt integration."""

from __future__ import annotations

from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def read(rel: str) -> str:
    return (ROOT / rel).read_text()


def write(rel: str, text: str) -> None:
    path = ROOT / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def replace_once(rel: str, old: str, new: str) -> None:
    text = read(rel)
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one exact match, found {count}")
    write(rel, text.replace(old, new, 1))


def regex_once(rel: str, pattern: str, replacement: str) -> None:
    text = read(rel)
    updated, count = re.subn(pattern, replacement, text, count=1, flags=re.S)
    if count != 1:
        raise RuntimeError(f"{rel}: expected one regex match, found {count}")
    write(rel, updated)


# ---------------------------------------------------------------------------
# ABI: one consistent little-endian return sequence for every integer width.
# AX is word 0, DX word 1, CX word 2, BX word 3.
# ---------------------------------------------------------------------------
replace_once(
    "llvm/lib/Target/X86/X86CallingConv.td",
    """// IA-16 return convention: i8 in AL, i16 in AX, i32 in DX:AX.
// The type legalizer splits i32 into two i16 halves (lo first, hi second),
// so assigning i16 to [AX, DX] gives us the standard DX:AX convention.
def RetCC_IA16 : CallingConv<[
  CCIfType<[i8], CCPromoteToType<i16>>,
  CCIfType<[i16], CCAssignToReg<[AX, DX]>>
]>;
""",
    """// IA-16 return convention. Values are split into 16-bit words in
// little-endian order: i8/i16 in AX, i32 in DX:AX, i64 in BX:CX:DX:AX.
// BX is normally callee-saved, so call lowering removes every actual return
// register from the call-preserved mask before register allocation.
def RetCC_IA16 : CallingConv<[
  CCIfType<[i8], CCPromoteToType<i16>>,
  CCIfType<[i16], CCAssignToReg<[AX, DX, CX, BX]>>
]>;
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """bool X86TargetLowering::CanLowerReturn(
    CallingConv::ID CallConv, MachineFunction &MF, bool isVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, isVarArg, MF, RVLocs, Context);
  return CCInfo.CheckReturn(Outs, RetCC_X86);
}
""",
    """bool X86TargetLowering::CanLowerReturn(
    CallingConv::ID CallConv, MachineFunction &MF, bool isVarArg,
    const SmallVectorImpl<ISD::OutputArg> &Outs, LLVMContext &Context,
    const Type *RetTy) const {
  SmallVector<ISD::OutputArg, 8> SplitOuts;
  const SmallVectorImpl<ISD::OutputArg> *OutsPtr = &Outs;
  if (Subtarget.is16Bit()) {
    for (const ISD::OutputArg &Out : Outs) {
      unsigned Parts = Out.VT == MVT::i64 ? 4 : Out.VT == MVT::i32 ? 2 : 1;
      for (unsigned I = 0; I != Parts; ++I) {
        ISD::OutputArg Part = Out;
        if (Parts != 1) {
          Part.VT = MVT::i16;
          Part.ArgVT = EVT(MVT::i16);
        }
        SplitOuts.push_back(Part);
      }
    }
    OutsPtr = &SplitOuts;
  }

  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, isVarArg, MF, RVLocs, Context);
  return CCInfo.CheckReturn(*OutsPtr, RetCC_X86);
}
""",
)

regex_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    r"  // IA-16: split i32 return values into two i16 halves \(lo in AX, hi in DX\)\.\n"
    r"  // i32 is registered for EFLAGS but the CC only handles i16\.\n"
    r"  SmallVector<ISD::OutputArg, 4> SplitOuts;.*?\n  SmallVector<CCValAssign, 16> RVLocs;",
    """  // IA-16: split scalar integer returns into 16-bit words. The return
  // convention assigns these words to AX, DX, CX, BX in little-endian order.
  SmallVector<ISD::OutputArg, 8> SplitOuts;
  SmallVector<SDValue, 8> SplitOutVals;
  const SmallVectorImpl<ISD::OutputArg> *OutsPtr = &Outs;
  const SmallVectorImpl<SDValue> *OutValsPtr = &OutVals;
  if (Subtarget.is16Bit()) {
    for (unsigned I = 0, E = Outs.size(); I != E; ++I) {
      unsigned Parts = Outs[I].VT == MVT::i64 ? 4
                       : Outs[I].VT == MVT::i32 ? 2
                                                : 1;
      if (Parts == 1) {
        SplitOuts.push_back(Outs[I]);
        SplitOutVals.push_back(OutVals[I]);
        continue;
      }

      ISD::OutputArg PartArg = Outs[I];
      PartArg.VT = MVT::i16;
      PartArg.ArgVT = EVT(MVT::i16);
      for (unsigned Part = 0; Part != Parts; ++Part)
        SplitOuts.push_back(PartArg);

      if (Parts == 2) {
        SDValue Lo, Hi;
        std::tie(Lo, Hi) =
            DAG.SplitScalar(OutVals[I], dl, MVT::i16, MVT::i16);
        SplitOutVals.push_back(Lo);
        SplitOutVals.push_back(Hi);
      } else {
        SDValue Lo32, Hi32, Word0, Word1, Word2, Word3;
        std::tie(Lo32, Hi32) =
            DAG.SplitScalar(OutVals[I], dl, MVT::i32, MVT::i32);
        std::tie(Word0, Word1) =
            DAG.SplitScalar(Lo32, dl, MVT::i16, MVT::i16);
        std::tie(Word2, Word3) =
            DAG.SplitScalar(Hi32, dl, MVT::i16, MVT::i16);
        SplitOutVals.append({Word0, Word1, Word2, Word3});
      }
    }
    OutsPtr = &SplitOuts;
    OutValsPtr = &SplitOutVals;
  }

  SmallVector<CCValAssign, 16> RVLocs;""",
)

# All IA-16 calls need a writable mask because an i64 result uses BX, which is
# otherwise callee-saved in cdecl/pascal/stdcall.
replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  if (ShouldDisableArgRegs || shouldDisableRetRegFromCSR(CallConv)) {
""",
    """  if (ShouldDisableArgRegs || shouldDisableRetRegFromCSR(CallConv) ||
      Subtarget.is16Bit()) {
""",
)

# Split result descriptors before CC assignment, then reconstruct original
# i32/i64 values after copying the physical result words.
replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, isVarArg, MF, RVLocs, *DAG.getContext());
  CCInfo.AnalyzeCallResult(Ins, RetCC_X86);

  // Copy all of the result registers out of their specified physreg.
  for (unsigned I = 0, InsIndex = 0, E = RVLocs.size(); I != E;
       ++I, ++InsIndex) {
""",
    """  SmallVector<ISD::InputArg, 8> SplitIns;
  SmallVector<unsigned, 8> IA16PartCounts;
  const SmallVectorImpl<ISD::InputArg> *InsPtr = &Ins;
  if (Subtarget.is16Bit()) {
    for (const ISD::InputArg &In : Ins) {
      unsigned Parts = In.VT == MVT::i64 ? 4 : In.VT == MVT::i32 ? 2 : 1;
      IA16PartCounts.push_back(Parts);
      for (unsigned I = 0; I != Parts; ++I) {
        ISD::InputArg Part = In;
        if (Parts != 1) {
          Part.VT = MVT::i16;
          Part.ArgVT = EVT(MVT::i16);
        }
        SplitIns.push_back(Part);
      }
    }
    InsPtr = &SplitIns;
  }

  SmallVector<CCValAssign, 16> RVLocs;
  CCState CCInfo(CallConv, isVarArg, MF, RVLocs, *DAG.getContext());
  CCInfo.AnalyzeCallResult(*InsPtr, RetCC_X86);

  SmallVector<SDValue, 8> ResultParts;

  // Copy all of the result registers out of their specified physreg.
  for (unsigned I = 0, E = RVLocs.size(); I != E; ++I) {
""",
)

replace_once(
    "llvm/lib/Target/X86/X86ISelLoweringCall.cpp",
    """    InVals.push_back(Val);
  }

  return Chain;
}
""",
    """    ResultParts.push_back(Val);
  }

  if (!Subtarget.is16Bit()) {
    InVals.append(ResultParts.begin(), ResultParts.end());
    return Chain;
  }

  unsigned PartIndex = 0;
  for (unsigned Parts : IA16PartCounts) {
    if (Parts == 1) {
      InVals.push_back(ResultParts[PartIndex++]);
      continue;
    }
    SDValue Lo32 = DAG.getNode(ISD::BUILD_PAIR, dl, MVT::i32,
                                ResultParts[PartIndex],
                                ResultParts[PartIndex + 1]);
    PartIndex += 2;
    if (Parts == 2) {
      InVals.push_back(Lo32);
      continue;
    }
    SDValue Hi32 = DAG.getNode(ISD::BUILD_PAIR, dl, MVT::i32,
                                ResultParts[PartIndex],
                                ResultParts[PartIndex + 1]);
    PartIndex += 2;
    InVals.push_back(DAG.getNode(ISD::BUILD_PAIR, dl, MVT::i64, Lo32, Hi32));
  }

  return Chain;
}
""",
)


# ---------------------------------------------------------------------------
# Runtime register order: BX:CX:DX:AX for i64 results.
# ---------------------------------------------------------------------------
for rel in (
    "compiler-rt/lib/builtins/ia16/ashldi3.S",
    "compiler-rt/lib/builtins/ia16/ashrdi3.S",
    "compiler-rt/lib/builtins/ia16/lshrdi3.S",
):
    text = read(rel)
    text = text.replace("Result: DX:CX:BX:AX", "Result: BX:CX:DX:AX")
    text = text.replace("movw    6(%bp), %bx     // val word 1",
                        "movw    6(%bp), %dx     // val word 1")
    text = text.replace("movw    10(%bp), %dx    // val word 3 (MSW)",
                        "movw    10(%bp), %bx    // val word 3 (MSW)")
    if rel.endswith("ashldi3.S"):
        text = text.replace("rclw    $1, %bx\n    rclw    $1, %cx\n    rclw    $1, %dx",
                            "rclw    $1, %dx\n    rclw    $1, %cx\n    rclw    $1, %bx")
    elif rel.endswith("ashrdi3.S"):
        text = text.replace("sarw    $1, %dx\n    rcrw    $1, %cx\n    rcrw    $1, %bx",
                            "sarw    $1, %bx\n    rcrw    $1, %cx\n    rcrw    $1, %dx")
    else:
        text = text.replace("shrw    $1, %dx\n    rcrw    $1, %cx\n    rcrw    $1, %bx",
                            "shrw    $1, %bx\n    rcrw    $1, %cx\n    rcrw    $1, %dx")
    write(rel, text)

replace_once(
    "compiler-rt/lib/builtins/ia16/muldi3.S",
    """// Result: DX:CX:BX:AX = a * b (low 64 bits)
""",
    """// Result: BX:CX:DX:AX = a * b (low 64 bits)
""",
)
replace_once(
    "compiler-rt/lib/builtins/ia16/muldi3.S",
    """    // Load result into DX:CX:BX:AX
    movw    -12(%bp), %ax   // word 0 (LSW)
    movw    -10(%bp), %bx   // word 1
    movw    -8(%bp), %cx    // word 2
    movw    -6(%bp), %dx    // word 3 (MSW)
""",
    """    // Load result into BX:CX:DX:AX
    movw    -12(%bp), %ax   // word 0 (LSW)
    movw    -10(%bp), %dx   // word 1
    movw    -8(%bp), %cx    // word 2
    movw    -6(%bp), %bx    // word 3 (MSW)
""",
)

for rel, noun in (
    ("compiler-rt/lib/builtins/ia16/udivdi3.S", "quotient"),
    ("compiler-rt/lib/builtins/ia16/umoddi3.S", "remainder"),
):
    text = read(rel).replace("Result: DX:CX:BX:AX", "Result: BX:CX:DX:AX")
    old = f"""    // Load {noun} into DX:CX:BX:AX
    movw    -{'16' if noun == 'quotient' else '8'}(%bp), %ax"""
    if old not in text:
        raise RuntimeError(f"{rel}: result load header not found")
    text = text.replace(f"// Load {noun} into DX:CX:BX:AX",
                        f"// Load {noun} into BX:CX:DX:AX")
    if noun == "quotient":
        text = text.replace("movw    -14(%bp), %bx   // quotient word 1\n"
                            "    movw    -12(%bp), %cx   // quotient word 2\n"
                            "    movw    -10(%bp), %dx   // quotient word 3 (MSW)",
                            "movw    -14(%bp), %dx   // quotient word 1\n"
                            "    movw    -12(%bp), %cx   // quotient word 2\n"
                            "    movw    -10(%bp), %bx   // quotient word 3 (MSW)")
    else:
        text = text.replace("movw    -6(%bp), %bx    // remainder word 1\n"
                            "    movw    -4(%bp), %cx    // remainder word 2\n"
                            "    movw    -2(%bp), %dx    // remainder word 3 (MSW)",
                            "movw    -6(%bp), %dx    // remainder word 1\n"
                            "    movw    -4(%bp), %cx    // remainder word 2\n"
                            "    movw    -2(%bp), %bx    // remainder word 3 (MSW)")
    write(rel, text)

for rel in (
    "compiler-rt/lib/builtins/ia16/divdi3.S",
    "compiler-rt/lib/builtins/ia16/moddi3.S",
):
    text = read(rel).replace("Result: DX:CX:BX:AX", "Result: BX:CX:DX:AX")
    text = text.replace("Return value is in DX:CX:BX:AX",
                        "Return value is in BX:CX:DX:AX")
    text = text.replace("negw    %ax\n    adcw    $0, %bx\n    negw    %bx\n"
                        "    adcw    $0, %cx\n    negw    %cx\n"
                        "    adcw    $0, %dx\n    negw    %dx",
                        "negw    %ax\n    adcw    $0, %dx\n    negw    %dx\n"
                        "    adcw    $0, %cx\n    negw    %cx\n"
                        "    adcw    $0, %bx\n    negw    %bx")
    write(rel, text)


# ---------------------------------------------------------------------------
# Build-system integration for an actual clang_rt.builtins-ia16 archive.
# ---------------------------------------------------------------------------
replace_once(
    "compiler-rt/cmake/builtin-config-ix.cmake",
    """set(HEXAGON hexagon)
set(X86 i386)
""",
    """set(HEXAGON hexagon)
set(IA16 ia16)
set(X86 i386)
""",
)
replace_once(
    "compiler-rt/cmake/builtin-config-ix.cmake",
    """set(ALL_BUILTIN_SUPPORTED_ARCH
  ${X86} ${X86_64} ${AMDGPU} ${ARM32} ${ARM64} ${AVR}
""",
    """set(ALL_BUILTIN_SUPPORTED_ARCH
  ${IA16} ${X86} ${X86_64} ${AMDGPU} ${ARM32} ${ARM64} ${AVR}
""",
)

replace_once(
    "compiler-rt/cmake/base-config-ix.cmake",
    """    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "i[2-6]86|x86|amd64")
""",
    """    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "ia16")
      test_target_arch(ia16 __ia16__ "--target=ia16-none-elf")
    elseif("${COMPILER_RT_DEFAULT_TARGET_ARCH}" MATCHES "i[2-6]86|x86|amd64")
""",
)

replace_once(
    "compiler-rt/cmake/Modules/CompilerRTUtils.cmake",
    """  check_symbol_exists(__hexagon__ "" __HEXAGON)
""",
    """  check_symbol_exists(__hexagon__ "" __HEXAGON)
  check_symbol_exists(__ia16__ "" __IA16)
""",
)
replace_once(
    "compiler-rt/cmake/Modules/CompilerRTUtils.cmake",
    """  elseif(__HEXAGON)
    add_default_target_arch(hexagon)
  elseif(__I386)
""",
    """  elseif(__HEXAGON)
    add_default_target_arch(hexagon)
  elseif(__IA16)
    add_default_target_arch(ia16)
  elseif(__I386)
""",
)

ia16_sources = """# IA-16 uses hand-written 8086-safe integer helpers. Generic sources remain
# available for soft floating point and the helpers that are expressible in C;
# filter_builtin_sources removes generic files shadowed by these assembly files.
set(ia16_SOURCES
  ${GENERIC_SOURCES}
  ia16/ashldi3.S
  ia16/ashlsi3.S
  ia16/ashrdi3.S
  ia16/ashrsi3.S
  ia16/divdi3.S
  ia16/divsi3.S
  ia16/far_memcpy.S
  ia16/lshrdi3.S
  ia16/lshrsi3.S
  ia16/moddi3.S
  ia16/modsi3.S
  ia16/muldi3.S
  ia16/mulsi3.S
  ia16/udivdi3.S
  ia16/udivsi3.S
  ia16/umoddi3.S
  ia16/umodsi3.S
)

"""
replace_once(
    "compiler-rt/lib/builtins/CMakeLists.txt",
    """# builtin support for Targets that have Arm state or have Thumb2
""",
    ia16_sources + "# builtin support for Targets that have Arm state or have Thumb2\n",
)

replace_once(
    "compiler-rt/lib/builtins/CMakeLists.txt",
    """      append_list_if(COMPILER_RT_HAS_${arch}_FLOAT16 -DCOMPILER_RT_HAS_FLOAT16 BUILTIN_CFLAGS_${arch})
""",
    """      if("${arch}" STREQUAL "ia16")
        list(APPEND BUILTIN_CFLAGS_${arch}
          -ffreestanding -fno-stack-protector -fno-pic -fno-pie)
      endif()
      append_list_if(COMPILER_RT_HAS_${arch}_FLOAT16 -DCOMPILER_RT_HAS_FLOAT16 BUILTIN_CFLAGS_${arch})
""",
)


# ---------------------------------------------------------------------------
# Regression tests.
# ---------------------------------------------------------------------------
write(
    "llvm/test/CodeGen/X86/ia16/i64-return.ll",
    r"""; RUN: llc -mtriple=ia16-none-elf -mcpu=8086 -O1 < %s | grep -v '\.cfi_' | FileCheck %s

; Four-word integer returns extend the established DX:AX i32 convention:
; word0=AX, word1=DX, word2=CX, word3=BX.

; CHECK-LABEL: ret64:
; CHECK-DAG: movw $1, %ax
; CHECK-DAG: movw $2, %dx
; CHECK-DAG: movw $3, %cx
; CHECK-DAG: movw $4, %bx
; CHECK: retw

define i64 @ret64() {
  ret i64 1125912791875585
}

declare i64 @external_ret64()

; CHECK-LABEL: call_ret64_high_word:
; CHECK: callw external_ret64
; CHECK: movw %bx, %ax
; CHECK: retw

define i16 @call_ret64_high_word() {
  %value = call i64 @external_ret64()
  %high = lshr i64 %value, 48
  %word = trunc i64 %high to i16
  ret i16 %word
}

; A passthrough must not save/restore BX around the return value.
; CHECK-LABEL: passthrough64:
; CHECK: callw external_ret64
; CHECK-NOT: popw %bx
; CHECK: retw

define i64 @passthrough64() {
  %value = call i64 @external_ret64()
  ret i64 %value
}
""",
)

print("IA-16 batch 2 transformations applied successfully")
