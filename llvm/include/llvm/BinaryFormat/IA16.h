//===- IA16.h - GNU IA-16 segmented ELF naming --------------------*- C++
//-*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#ifndef LLVM_BINARYFORMAT_IA16_H
#define LLVM_BINARYFORMAT_IA16_H
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/StringRef.h"
#include <cassert>
namespace llvm {
// GNU SEGELF companion sections replace a terminal '$', '!' or '&' marker
// with the requested boundary marker; ordinary section names append it.
// Share this grammar between the assembler and consumers of companion names.
inline SmallString<128> getIA16SegelfAuxSectionName(StringRef Name,
                                                    char Suffix) {
  assert((Suffix == '!' || Suffix == '&') && "invalid SEGELF suffix");
  SmallString<128> AuxName(Name);
  if (!AuxName.empty()) {
    char Tail = AuxName.back();
    if (Tail == Suffix)
      return AuxName;
    if (Tail == '$' || Tail == '!' || Tail == '&')
      AuxName.pop_back();
  }
  AuxName.push_back(Suffix);
  return AuxName;
}
} // namespace llvm
#endif
