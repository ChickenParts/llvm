//===-- M68kCallingConv.td - Calling Conventions for M68k --*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
///
/// \file
/// This describes the calling conventions for the M68k architectures. These
/// conventions assume Int to be 4 bytes and 4 byte aligned, except for the
/// target-specific classic Macintosh Pascal convention below.
///
//===----------------------------------------------------------------------===//

// TODO Verify C convention follows SysV M68K ABI

class CCIfSubtarget<string F, CCAction A>
    : CCIf<!strconcat("State.getMachineFunction()."
                      "getSubtarget<M68kSubtarget>().", F), A>;

//===----------------------------------------------------------------------===//
// Return Value Calling Conventions
//===----------------------------------------------------------------------===//

/// M68k C return convention.
def RetCC_M68k_C : CallingConv<[
  CCIfPtr<CCAssignToReg<[A0]>>,
  CCIfSubtarget<"usesHardFloatABI()",
                CCIfType<[f32, f64], CCAssignToReg<[FP0]>>>,
  CCIfSubtarget<"usesNativeFPU()",
                CCIfType<[f32], CCBitConvertToType<i32>>>,
  CCIfSubtarget<"usesNativeFPU()",
                CCIfType<[f64], CCCustom<"CC_M68k_NativeF64Return">>>,
  CCIfType<[i1],   CCPromoteToType<i8>>,
  CCIfType<[i8],   CCAssignToReg<[BD0, BD1]>>,
  CCIfType<[i16],  CCAssignToReg<[WD0, WD1]>>,
  CCIfType<[i32],  CCAssignToReg<[D0, D1]>>,
]>;

/// NeXTSTEP's C ABI uses D0 for pointer results but keeps other scalar
/// results in the generic M68k C registers.
def RetCC_M68k_NeXT_C : CallingConv<[
  CCIfPtr<CCAssignToReg<[D0]>>,
  CCDelegateTo<RetCC_M68k_C>
]>;

/// M68k fastcc return convention.
/// This convention allows to return up to 16 bytes in registers which can be
/// split among 16 1-byte values or used for a single 16-byte value.
/// TODO: Verify its functionality and write tests
def RetCC_M68k_Fast : CallingConv<[
  CCIfPtr<CCAssignToReg<[A0]>>,
  CCIfType<[i1],   CCPromoteToType<i8>>,
  CCIfType<[i8],   CCAssignToReg<[BD0, BD1]>>,
  CCIfType<[i16],  CCAssignToReg<[WD0, WD1, WA0, WA1]>>,
  CCIfType<[i32],  CCAssignToReg<[D0, D1, A0, A1]>>,
]>;

/// Generic M68k_RTD returns retain the C register convention. The classic
/// Macintosh specialization rejects values until caller-allocated Pascal
/// result slots are represented explicitly.
def RetCC_M68k_RTD : CallingConv<[
  CCIfSubtarget<"isClassicMacOS()",
                CCCustom<"CC_M68k_Pascal_RejectReturn">>,
  CCDelegateTo<RetCC_M68k_C>
]>;

/// This is the root return-value convention for the M68k backend.
def RetCC_M68k : CallingConv<[
  CCIfCC<"CallingConv::Fast", CCDelegateTo<RetCC_M68k_Fast>>,
  CCIfCC<"CallingConv::M68k_RTD", CCDelegateTo<RetCC_M68k_RTD>>,
  CCIfSubtarget<"isOSNextStep()",
                CCIfCC<"CallingConv::C",
                      CCDelegateTo<RetCC_M68k_NeXT_C>>>,
  CCDelegateTo<RetCC_M68k_C>
]>;

//===----------------------------------------------------------------------===//
// M68k C Calling Convention
//===----------------------------------------------------------------------===//

/// CC_M68k_Common - In all conventional M68k C calling conventions, extra
/// integer and FP values are spilled on the stack.
def CC_M68k_Common : CallingConv<[
  /// Handles byval parameters.
  CCIfByVal<CCPassByVal<4, 4>>,

  /// Native-FPU mode retains the established stack-passed floating arguments.
  CCIfSubtarget<"usesNativeFPU()",
                CCIfType<[f32], CCAssignToStack<4, 4>>>,
  CCIfSubtarget<"usesNativeFPU()",
                CCIfType<[f64], CCAssignToStack<8, 4>>>,

  /// Integer values get stored in stack slots that are 4 bytes in
  /// size and 4-byte aligned.
  CCIfType<[i32],  CCAssignToStack<4, 4>>
]>;

def CC_M68k_Fast : CallingConv<[
  /// Promote i1/i8/i16 arguments to i32.
  CCIfType<[i1, i8, i16], CCPromoteToType<i32>>,

  /// The 'nest' parameter, if any, is passed in A1.
  CCIfNest<CCAssignToReg<[A1]>>, // FIXME verify if this is correct

  /// Since M68k uses %An for pointers and we want them be passed in regs
  /// too we have to use custom function.
  CCIfType<[i32], CCCustom<"CC_M68k_Any_AssignToReg">>,

  /// Otherwise, same as everything else.
  CCDelegateTo<CC_M68k_Common>
]>;

def CC_M68k_C : CallingConv<[
  /// Promote i1/i8/i16 arguments to i32.
  CCIfType<[i1, i8, i16], CCPromoteToType<i32>>,

  /// The 'nest' parameter, if any, is passed in A1.
  CCIfNest<CCAssignToReg<[A1]>>, // FIXME verify if this is correct

  /// Use registers only if 'inreg' used and the call is not vararg
  CCIfNotVarArg<CCIfInReg<CCIfType<[i32], CCAssignToReg<[D0, D1]>>>>,

  // TODO: Support for 'sret'

  /// Otherwise, same as everything else.
  CCDelegateTo<CC_M68k_Common>
]>;

/// Classic Macintosh Pascal parameters use two-byte alignment and are laid out
/// in reverse source order because the caller pushes parameters left-to-right.
def CC_M68k_ClassicPascal : CallingConv<[
  CCIfByVal<CCCustom<"CC_M68k_Pascal_AssignToStack">>,
  CCIfType<[i1, i8, i16, i32],
           CCCustom<"CC_M68k_Pascal_AssignToStack">>,
  CCCustom<"CC_M68k_Pascal_RejectArgument">
]>;

/// M68k_RTD retains its established C-layout behavior on generic M68k targets,
/// but is the compiler-level Pascal ABI hook for the classic Macintosh target.
def CC_M68k_RTD : CallingConv<[
  CCIfSubtarget<"isClassicMacOS()",
                CCDelegateTo<CC_M68k_ClassicPascal>>,
  CCDelegateTo<CC_M68k_C>
]>;

/// This is the root argument convention for the M68k backend.
def CC_M68k : CallingConv<[
  CCIfCC<"CallingConv::Fast", CCDelegateTo<CC_M68k_Fast>>,
  CCIfCC<"CallingConv::M68k_RTD", CCDelegateTo<CC_M68k_RTD>>,
  // NeXT's memory-mode aggregate result address is passed in A1.
  CCIfCC<"CallingConv::C", CCIfSubtarget<"isOSNextStep()",
                CCIfSRet<CCAssignToReg<[A1]>>>>,
  // The NeXT static chain uses A0, so it can coexist with A1 sret.
  CCIfCC<"CallingConv::C", CCIfSubtarget<"isOSNextStep()",
                CCIfNest<CCAssignToReg<[A0]>>>>,
  CCDelegateTo<CC_M68k_C>
]>;

//===----------------------------------------------------------------------===//
// Callee-saved Registers.
//===----------------------------------------------------------------------===//

def CSR_NoRegs : CalleeSavedRegs<(add)>;

// A5 - BP
// A6 - FP
def CSR_STD : CalleeSavedRegs<(add D2, D3, D4, D5, D6, D7,
                                   A2, A3, A4, A5, A6)>;
def CSR_STD_FPU : CalleeSavedRegs<(add D2, D3, D4, D5, D6, D7,
                                       A2, A3, A4, A5, A6,
                                       FP2, FP3, FP4, FP5, FP6, FP7)>;
