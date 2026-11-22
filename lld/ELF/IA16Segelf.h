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
#include "SymbolTable.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/BinaryFormat/ELF.h"
#include "llvm/BinaryFormat/IA16.h"
namespace lld::elf {
// Windows reserves the first paragraph of the automatic data segment.
inline constexpr uint64_t IA16NEInstanceSize = 16;

inline llvm::SmallVector<InputSectionBase *, 1>
getIA16SegelfPrimaryCandidates(const SectionBase &Companion) {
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

inline llvm::SmallVector<InputSectionBase *, 1>
getIA16SegelfPrimarySections(const SectionBase &Companion) {
  llvm::SmallVector<InputSectionBase *, 1> Result;
  auto *CompanionInput = llvm::dyn_cast<InputSectionBase>(&Companion);
  if (!CompanionInput ||
      (!Companion.name.ends_with("!") && !Companion.name.ends_with("&")) ||
      !Companion.file || Companion.file->kind() != InputFile::ObjKind)
    return Result;

  // SHF_LINK_ORDER is the producer-supplied exact association. Validate the
  // name as well so legacy objects whose companions inherited an unrelated
  // link-order dependency continue through the unambiguous-name fallback.
  if ((CompanionInput->flags & llvm::ELF::SHF_LINK_ORDER) &&
      CompanionInput->link < Companion.file->getSections().size()) {
    InputSectionBase *Primary =
        Companion.file->getSections()[CompanionInput->link];
    if (Primary && Primary->file == Companion.file &&
        !Primary->name.ends_with("!") && !Primary->name.ends_with("&") &&
        llvm::getIA16SegelfAuxSectionName(
            Primary->name, Companion.name.back()) == Companion.name) {
      Result.push_back(Primary);
      return Result;
    }
  }

  // Name matching remains useful for older objects, but is safe only when it
  // identifies one primary. Never turn a shared spelling into a guess.
  Result = getIA16SegelfPrimaryCandidates(Companion);
  if (Result.size() > 1)
    Result.clear();
  return Result;
}

// Common symbols are allocated later in synthetic COMMON BSS sections. Their
// named auxiliaries can refer to either an empty default .bss placeholder or,
// in older objects, an empty .bss! section with no primary association. In
// those cases the named global's section is the actual common allocation.
// Keep live/nonempty primaries and ambiguous associations authoritative.
inline Symbol *getIA16SegelfCommonBSSCompanion(Ctx &ctx, const Symbol &aux) {
  if (!aux.isDefined() || aux.isLocal() || !aux.getName().ends_with("!"))
    return nullptr;

  const auto *defined = llvm::cast<Defined>(&aux);
  const auto *companion =
      llvm::dyn_cast_or_null<InputSectionBase>(defined->section);
  if (!companion || companion->name != ".bss!" ||
      companion->type != llvm::ELF::SHT_PROGBITS || companion->getSize() != 0 ||
      !(companion->flags & llvm::ELF::SHF_ALLOC))
    return nullptr;

  auto primaries = getIA16SegelfPrimarySections(*defined->section);
  bool isEmptyBSSPlaceholder = false;
  if (primaries.size() == 1) {
    const InputSectionBase *primary = primaries.front();
    isEmptyBSSPlaceholder =
        primary->name == ".bss" && primary->type == llvm::ELF::SHT_NOBITS &&
        primary->getSize() == 0 && (primary->flags & llvm::ELF::SHF_ALLOC);
  } else if (primaries.empty() &&
             getIA16SegelfPrimaryCandidates(*defined->section).empty()) {
    isEmptyBSSPlaceholder = true;
  }
  if (!isEmptyBSSPlaceholder)
    return nullptr;

  Symbol *target = ctx.symtab->find(aux.getName().drop_back());
  const auto *targetDefined = llvm::dyn_cast_or_null<Defined>(target);
  const auto *common =
      targetDefined ? llvm::dyn_cast_or_null<BssSection>(targetDefined->section)
                    : nullptr;
  if (!common || common->name != "COMMON")
    return nullptr;
  return target;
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
