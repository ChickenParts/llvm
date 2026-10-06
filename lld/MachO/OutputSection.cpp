//===- OutputSection.cpp --------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "OutputSection.h"
#include "InputSection.h"
#include "OutputSegment.h"

using namespace llvm;
using namespace lld;
using namespace lld::macho;

uint64_t OutputSection::getSegmentOffset() const { return addr - parent->addr; }

void OutputSection::assignAddressesToStartEndSymbols() {
  auto setValue = [&](Defined *d, uint64_t address) {
    // NeXT preload boundary aliases are external N_SECT symbols attached to
    // this section. Other linker-defined boundary symbols remain absolute.
    d->value = d->isAbsolute() ? address : address - d->isec()->getVA(0);
  };
  for (Defined *d : sectionStartSymbols)
    setValue(d, addr);
  for (Defined *d : sectionEndSymbols)
    setValue(d, addr + getSize());
}
