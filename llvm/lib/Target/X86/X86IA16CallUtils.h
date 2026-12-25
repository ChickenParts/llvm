//===-- X86IA16CallUtils.h - IA-16 near/far call helpers -*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H
#define LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H

#include "llvm/IR/DataLayout.h"
#include "llvm/IR/Function.h"
#include "llvm/IR/Instructions.h"
#include "llvm/IR/Module.h"

namespace llvm {

/// Return whether \p AddressSpace denotes far IA-16 code in \p DL.
///
/// Address space 6 is the canonical explicit far-code space. Address space 1
/// is the model-dependent program space and is far only in medium and large
/// models. Address space 3 remains accepted for source compatibility with the
/// historical `__far` macro, which predates the separate code address spaces;
/// it is interpreted as code only at call/function sites.
inline bool isIA16FarCodeAddressSpace(unsigned AddressSpace,
                                      const DataLayout &DL) {
  if (AddressSpace == 3 || AddressSpace == 6)
    return true;

  return AddressSpace == DL.getProgramAddressSpace() &&
         DL.getPointerSizeInBits(AddressSpace) == 32;
}

/// Return whether \p F is entered by CALL FAR and must return with RETF.
///
/// Keep X86_Far16 as a compatibility spelling, but make code distance
/// independent of the argument-placement and cleanup convention so far cdecl,
/// Pascal, stdcall, and Watcom functions retain their own ABI rules.
inline bool isIA16FarFunction(const Function &F) {
  if (F.getCallingConv() == CallingConv::X86_Far16 ||
      F.getCallingConv() == CallingConv::X86_IA16_FarCallback)
    return true;

  const Module *M = F.getParent();
  return M && isIA16FarCodeAddressSpace(F.getAddressSpace(),
                                        M->getDataLayout());
}

/// Return whether \p F is a compiler-managed far callback whose incoming
/// general-purpose and segment registers are restored from the editable
/// callback frame. The marker is deliberately gated by the far-function test:
/// malformed IR must not make a near function use the callback entry ABI.
inline bool isIA16FarCallback(const Function &F) {
  // The calling convention is the type-level identity. Keep accepting the
  // marker for hand-written IR produced before CC132 existed, but still gate
  // that compatibility path by the far-code address space.
  return F.getCallingConv() == CallingConv::X86_IA16_FarCallback ||
         (F.hasFnAttribute("ia16-far-callback") && isIA16FarFunction(F));
}

/// Return whether the IA-16 function owns the all-register save area.
///
/// A callback's body owns an editable image of every incoming IA-16 register.
/// Keep this entry save list separate from the callback CC's no-register
/// call-preserved mask because the entry is reached by a foreign FAR CALL
/// rather than an ordinary compiler-generated call.
inline bool isIA16SavedRegisterFunction(const Function &F) {
  return F.getCallingConv() == CallingConv::X86_INTR || isIA16FarCallback(F);
}

/// Return whether F is an IA-16 interrupt whose entry owns a private
/// resident stack.  Keep this marker separate from the ordinary interrupt
/// calling convention: the public register/frame ABI is still X86_INTR, while
/// only the frame lowering changes the stack used by the body.
inline bool isIA16PrivateStackInterrupt(const Function &F) {
  return F.getCallingConv() == CallingConv::X86_INTR &&
         F.hasFnAttribute("ia16-private-stack");
}

inline bool isIA16PrivateStackEntry(const Function &F) {
  return isIA16SavedRegisterFunction(F) &&
         F.hasFnAttribute("ia16-private-stack");
}

/// Return whether F uses the IA-16 ordinary interrupt terminal tailchain.
/// The ordinary ABI keeps the hardware IRET frame on the interrupted stack;
/// only the private-stack form needs the resident transition scratch.
inline bool isIA16OrdinaryIretTailchain(const Function &F) {
  return isIA16SavedRegisterFunction(F) &&
         F.hasFnAttribute("ia16-iret-tailchain") &&
         !isIA16PrivateStackEntry(F);
}

/// Return whether F owns the compiler-managed 386+ real-mode interrupt
/// service boundary. The type-level calling convention distinguishes this
/// near helper from an ordinary function; the string marker is retained so
/// malformed IR can be rejected by frame lowering.
inline bool isIA16InterruptService32(const Function &F) {
  return F.getCallingConv() == CallingConv::X86_IA16_InterruptService32 &&
         F.hasFnAttribute("ia16-interrupt-service32");
}

/// Return whether \p CB must use CALL FAR.
///
/// The called operand, rather than the caller's ABI or the argument calling
/// convention, owns the near/far decision. This also covers indirect calls,
/// whose only reliable distance information is the function-pointer address
/// space.
inline bool isIA16FarCall(const CallBase &CB) {
  if (CB.getCallingConv() == CallingConv::X86_Far16 ||
      CB.getCallingConv() == CallingConv::X86_IA16_FarCallback)
    return true;

  const Function *Caller = CB.getFunction();
  if (!Caller || !Caller->getParent())
    return false;

  unsigned AddressSpace =
      CB.getCalledOperand()->getType()->getPointerAddressSpace();
  return isIA16FarCodeAddressSpace(
      AddressSpace, Caller->getParent()->getDataLayout());
}

} // namespace llvm

#endif // LLVM_LIB_TARGET_X86_X86IA16CALLUTILS_H
