//===- DJGPP.h - DJGPP target spelling ---------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_TARGETPARSER_DJGPP_H
#define LLVM_TARGETPARSER_DJGPP_H

#include "llvm/TargetParser/Triple.h"

namespace llvm {
inline bool isDJGPP(const Triple &T) {
  return T.getArch() == Triple::x86 && T.getOS() == Triple::MSDOS &&
         T.getOSName() == "msdosdjgpp";
}
} // namespace llvm

#endif
