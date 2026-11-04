//===- IA16Segelf.h - GNU IA-16 companion section associations -----*- C++
//-*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
#ifndef LLD_ELF_IA16SEGELF_H
#define LLD_ELF_IA16SEGELF_H
#include "InputFiles.h"
#include "InputSection.h"
#include "Symbols.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/BinaryFormat/IA16.h"
namespace lld::elf {
// Windows reserves the first paragraph of the automatic data segment.
inline constexpr uint64_t IA16NEInstanceSize = 16;
inline llvm::SmallVector<InputSectionBase *, 1>
getIA16SegelfPrimarySections(const SectionBase &Companion) {
  llvm::SmallVector<InputSectionBase *, 1> Result;
  if ((!Companion.name.ends_with("!") && !Companion.name.ends_with("&")) ||
      !Companion.file || Companion.file->kind() != InputFile::ObjKind)
    return Result;
  for (InputSectionBase *Sec : Companion.file->getSections())
    if (Sec && !Sec->name.ends_with("!") && !Sec->name.ends_with("&") &&
        llvm::getIA16SegelfAuxSectionName(Sec->name, Companion.name.back()) ==
            Companion.name)
      Result.push_back(Sec);
  return Result;
}

// A selector may use the section symbol for the primary's companion section
// instead of the named companion used by the offset subtraction.
inline bool isIA16SegelfSelectorFor(const Symbol &target, const Symbol &sub,
                                    const Symbol &selector) {
  if (&sub == &selector)
    return true;
  const auto *primary = llvm::dyn_cast<Defined>(&target);
  const auto *aux = llvm::dyn_cast<Defined>(&selector);
  if (!primary || !primary->section || !aux || !aux->section)
    return false;
  for (InputSectionBase *sec : getIA16SegelfPrimarySections(*aux->section))
    if (sec == primary->section)
      return true;
  return false;
}
} // namespace lld::elf
#endif
