//===- SymbolTable.cpp ----------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "SymbolTable.h"
#include "ConcatOutputSection.h"
#include "Config.h"
#include "InputFiles.h"
#include "InputSection.h"
#include "Symbols.h"
#include "SyntheticSections.h"
#include "Target.h"
#include "lld/Common/CommonLinkerContext.h"
#include "lld/Common/ErrorHandler.h"
#include "lld/Common/Memory.h"
#include "llvm/Demangle/Demangle.h"
#include "llvm/Object/ObjectFile.h"
#include <optional>

using namespace llvm;
using namespace lld;
using namespace lld::macho;

Symbol *SymbolTable::find(CachedHashStringRef cachedName) {
  const Shard &shard = shardFor(cachedName);
  auto it = shard.map.find(cachedName);
  return it == shard.map.end() ? nullptr : it->second;
}

std::pair<Symbol *, bool> SymbolTable::insert(CachedHashStringRef name,
                                              const InputFile *file) {
  Shard &shard = shardFor(name);
  auto p = shard.map.insert({name, nullptr});

  Symbol *sym;
  if (!p.second) {
    // Name already present in the symbol table.
    sym = p.first->second;
  } else {
    // Name is a new symbol.
    sym = reinterpret_cast<Symbol *>(makeThreadLocal<SymbolUnion>());
    symVector.push_back(sym);
    p.first->second = sym;
  }

  sym->isUsedInRegularObj |= !file || isa<ObjFile>(file);
  return {sym, p.second};
}

static std::optional<bool> isDirectSymbol(MemoryBufferRef mb,
                                          StringRef name) {
  if (identify_magic(mb.getBuffer()) == file_magic::bitcode)
    return true;
  auto objectFile = object::ObjectFile::createObjectFile(mb);
  if (!objectFile) {
    consumeError(objectFile.takeError());
    return std::nullopt;
  }
  for (const object::SymbolRef &symbol : (*objectFile)->symbols()) {
    auto symbolName = symbol.getName();
    if (!symbolName) {
      consumeError(symbolName.takeError());
      return std::nullopt;
    }
    if (*symbolName != name)
      continue;
    auto flags = symbol.getFlags();
    if (!flags) {
      consumeError(flags.takeError());
      return std::nullopt;
    }
    return !(*flags & object::SymbolRef::SF_Indirect);
  }
  return std::nullopt;
}

static std::optional<bool>
isDirectArchiveSymbol(const object::Archive::Symbol &sym, StringRef name) {
  auto child = sym.getMember();
  if (!child) {
    consumeError(child.takeError());
    return std::nullopt;
  }
  auto mb = child->getMemoryBufferRef();
  if (!mb) {
    consumeError(mb.takeError());
    return std::nullopt;
  }
  return isDirectSymbol(*mb, name);
}

static void extractLazyObject(LazyObject *lazy, StringRef reason) {
  if (target->isNeXTStatic())
    extract(*lazy->getFile(), reason);
  else
    referenceSymbol(reason);
}

// Move local symbols at \p fromOff in \p fromIsec into \p toIsec, unless that
// symbol is \p skip, in which case we just remove it.
static void transplantSymbolsAtOffset(InputSection *fromIsec,
                                      InputSection *toIsec, Defined *skip,
                                      uint64_t fromOff, uint64_t toOff) {
  // Ensure the symbols will still be in address order after our insertions.
  auto symSucceedsOff = [](uint64_t off, const Symbol *s) {
    return cast<Defined>(s)->value > off;
  };
  auto insertIt = llvm::upper_bound(toIsec->symbols, toOff, symSucceedsOff);
  // toIsec->symbols is partitioned by toOff. The list is sorted,
  // so it's enough to check the two ends against insertIt.
  assert((insertIt == toIsec->symbols.begin() ||
          !symSucceedsOff(toOff, toIsec->symbols.front())) &&
         (insertIt == toIsec->symbols.end() ||
          symSucceedsOff(toOff, toIsec->symbols.back())) &&
         "Symbols in toIsec must be partitioned by toOff.");
  llvm::erase_if(fromIsec->symbols, [&](Symbol *s) {
    auto *d = cast<Defined>(s);
    if (d == skip)
      return true;
    if (d->value != fromOff || d->isExternal())
      return false;

    // This repeated insertion will be quadratic unless insertIt is the end
    // iterator. However, that is typically the case for files that have
    // .subsections_via_symbols set.
    insertIt = toIsec->symbols.insert(insertIt, d);
    d->originalIsec = toIsec;
    d->value = toOff;
    // We don't want to have more than one unwindEntry at a given address, so
    // drop the redundant ones. We can safely drop the unwindEntries of the
    // symbols in fromIsec since we will be adding another unwindEntry as we
    // finish parsing toIsec's file. (We can assume that toIsec has its own
    // unwindEntry because of the ODR.)
    d->originalUnwindEntry = nullptr;
    return true;
  });
}

Defined *SymbolTable::addDefined(CachedHashStringRef hashedName,
                                 InputFile *file, InputSection *isec,
                                 uint64_t value, uint64_t size, bool isWeakDef,
                                 bool isPrivateExtern,
                                 bool isReferencedDynamically, bool noDeadStrip,
                                 bool isWeakDefCanBeHidden, bool isCold,
                                 bool isFixedVMImport,
                                 bool isFixedVMImportMarker) {
  StringRef name = hashedName.val();
  bool overridesWeakDef = false;
  auto [s, wasInserted] = insert(hashedName, file);

  assert(!file || !isa<BitcodeFile>(file) || !isec);

  if (!wasInserted) {
    if (auto *defined = dyn_cast<Defined>(s)) {
      // The marker participates in archive extraction by its exact symbol
      // name, but matching ABS0 file-definition records are metadata rather
      // than competing runtime definitions. Keep malformed or unrelated
      // definitions on the normal duplicate-diagnostic path.
      bool incomingIsFileMarker =
          isec == nullptr && value == 0 &&
          name.starts_with(".file_definition_");
      bool existingIsFileMarker =
          defined->isAbsolute() && defined->value == 0 &&
          name.starts_with(".file_definition_");
      bool fixedVMFileMarkerPair =
          (isFixedVMImportMarker &&
           (defined->isFixedVMImportMarker() || existingIsFileMarker)) ||
          (defined->isFixedVMImportMarker() && incomingIsFileMarker);
      // Once local bookkeeping replaces the validated host marker, clear the
      // marker state so a later second local definition remains a duplicate.
      bool replacingFixedVMFileMarker =
          defined->isFixedVMImportMarker() && incomingIsFileMarker &&
          !isFixedVMImportMarker;
      if (fixedVMFileMarkerPair && !replacingFixedVMFileMarker)
        return defined;

      bool replacingFixedVMImport =
          defined->isFixedVMImport() && !isFixedVMImport;
      if (replacingFixedVMImport) {
        fixedVMReferences.erase(s);
        fixedVMLazySymbols.erase(s);
      } else if (isFixedVMImport && !defined->isFixedVMImport()) {
        return defined;
      }

      if (isWeakDef && !replacingFixedVMImport &&
          !replacingFixedVMFileMarker) {
        // See further comment in createDefined() in InputFiles.cpp
        if (defined->isWeakDef()) {
          defined->privateExtern &= isPrivateExtern;
          defined->weakDefCanBeHidden &= isWeakDefCanBeHidden;
          defined->referencedDynamically |= isReferencedDynamically;
          defined->noDeadStrip |= noDeadStrip;
          // If either weak definition is cold, the merged symbol is cold.
          // This matches the behavior of both ld-prime and ld64.
          defined->cold |= isCold;
        }
        if (auto concatIsec = dyn_cast_or_null<ConcatInputSection>(isec)) {
          concatIsec->wasCoalesced = true;
          // Any local symbols that alias the coalesced symbol should be moved
          // into the prevailing section. Note that we have sorted the symbols
          // in ObjFile::parseSymbolsPrepare() such that extern weak symbols
          // appear last, so we don't need to worry about subsequent symbols
          // being added to an already-coalesced section.
          if (defined->isec())
            transplantSymbolsAtOffset(concatIsec, defined->isec(),
                                      /*skip=*/nullptr, value, defined->value);
        }
        return defined;
      }

      if (!replacingFixedVMImport && !replacingFixedVMFileMarker &&
          !isWeakDef && defined->isWeakDef()) {
        if (auto concatIsec =
                dyn_cast_or_null<ConcatInputSection>(defined->isec())) {
          concatIsec->wasCoalesced = true;
          if (isec)
            transplantSymbolsAtOffset(concatIsec, isec, defined, defined->value,
                                      value);
        }
      } else if (!replacingFixedVMImport && !replacingFixedVMFileMarker &&
                 !isWeakDef) {
        shardFor(hashedName)
            .dupSymDiags.push_back({nextDriverKey(), defined->getFile(),
                                    defined->originalIsec, defined->value, file,
                                    isec, value, defined});
      }
    } else if (auto *dysym = dyn_cast<DylibSymbol>(s)) {
      overridesWeakDef = !isWeakDef && dysym->isWeakDef();
      dysym->unreference();
    } else if (auto *undef = dyn_cast<Undefined>(s)) {
      if (isFixedVMImport)
        fixedVMReferences.insert(s);
      if (undef->wasBitcodeSymbol && !isFixedVMImport) {
        auto objFile = dyn_cast<ObjFile>(file);
        if (!objFile) {
          // The file must be a native object file, as opposed to potentially
          // being another bitcode file. A situation arises when some symbols
          // are defined thru `module asm` and thus they are not present in the
          // bitcode's symbol table. Consider bitcode modules `A`, `B`, and `C`.
          // LTO compiles only `A` and `C`, since there's no explicit symbol
          // reference to `B` other than a symbol from `A` via `module asm`.
          // After LTO is finished, the missing symbol now appears in the
          // resulting object file for `A`, which  prematurely resolves another
          // prevailing symbol with `B` that hasn't been compiled, instead of
          // the resulting object for `C`. Consequently, an incorrect
          // relocation is generated for the prevailing symbol.
          assert(isa<BitcodeFile>(file) && "Bitcode file is expected.");
          std::string message =
              "The pending prevailing symbol(" + name.str() +
              ") in the bitcode file(" + toString(undef->getFile()) +
              ") is overridden by a non-native object (from bitcode): " +
              toString(file);
          error(message);
        } else if (!objFile->builtFromBitcode) {
          // Ideally, this should be an object file compiled from a bitcode
          // file. However, this might not hold true if a LC linker option is
          // used. In case LTO internalizes a prevailing hidden weak symbol,
          // there's a situation where an unresolved prevailing symbol might be
          // linked with the corresponding one from a native library, which is
          // loaded later after LTO. Although this could potentially result in
          // an ODR violation, we choose to permit this scenario as a warning.
          std::string message = "The pending prevailing symbol(" + name.str() +
                                ") in the bitcode file(" +
                                toString(undef->getFile()) +
                                ") is overridden by a post-processed native "
                                "object (from native archive): " +
                                toString(file);
          warn(message);
        } else {
          // Preserve the original bitcode file name (instead of using the
          // object file name).
          file = undef->getFile();
        }
      }
    }
    // Defined symbols take priority over other types of symbols, so in case
    // of a name conflict, we fall through to the replaceSymbol() call below.
  }

  // With -flat_namespace, all extern symbols in dylibs are interposable.
  bool interposable = ((config->namespaceKind == NamespaceKind::flat &&
                        config->outputType != MachO::MH_EXECUTE) ||
                       config->interposable) &&
                      !isPrivateExtern;
  Defined *defined = replaceSymbol<Defined>(
      s, name, file, isec, value, size, isWeakDef, /*isExternal=*/true,
      isPrivateExtern, /*includeInSymtab=*/true, isReferencedDynamically,
      noDeadStrip, overridesWeakDef, isWeakDefCanBeHidden, interposable, isCold,
      isFixedVMImport, isFixedVMImportMarker);
  return defined;
}

Symbol *SymbolTable::addFixedVMImport(StringRef name, InputFile *file,
                                      uint64_t value, bool isWeakDef,
                                      bool isReferencedDynamically,
                                      bool noDeadStrip, bool isPrivateExtern) {
  if (Symbol *s = find(name)) {
    if (auto *lazy = dyn_cast<LazyArchive>(s)) {
      auto *obj = dyn_cast<ObjFile>(file);
      if (!obj || !lazy->isFrom(*obj))
        return s;
    } else if (auto *lazy = dyn_cast<LazyObject>(s)) {
      if (lazy->getFile() != file)
        return s;
    }
  }
  return addDefined(name, file, /*isec=*/nullptr, value, /*size=*/0, isWeakDef,
                    isPrivateExtern, isReferencedDynamically, noDeadStrip,
                    /*isWeakDefCanBeHidden=*/false,
                    /*isCold=*/false, /*isFixedVMImport=*/true);
}

Symbol *SymbolTable::aliasDefined(Defined *src, StringRef target,
                                  InputFile *newFile, bool makePrivateExtern) {
  bool isPrivateExtern = makePrivateExtern || src->privateExtern;
  if (src->isFixedVMImport())
    return addFixedVMImport(target, newFile, src->value, src->isWeakDef(),
                            src->referencedDynamically, src->noDeadStrip,
                            isPrivateExtern);
  return addDefined(target, newFile, src->isec(), src->value, src->size,
                    src->isWeakDef(), isPrivateExtern,
                    src->referencedDynamically, src->noDeadStrip,
                    src->weakDefCanBeHidden, src->cold);
}

void SymbolTable::addPendingAlias(StringRef name, StringRef target,
                                  InputFile *file, bool isPrivateExtern) {
  StringRef savedName = saver().save(name);
  StringRef savedTarget = saver().save(target);
  auto [s, wasInserted] = insert(CachedHashStringRef(savedName), file);

  // The first N_INDR owns the public name. Keep every input alias record so
  // createAliases() can still diagnose real duplicate definitions.
  pendingAliases.try_emplace(savedName, savedTarget);
  if (wasInserted) {
    replaceSymbol<AliasSymbol>(s, file, savedName, savedTarget,
                               isPrivateExtern);
    return;
  }

  if (auto *undefined = dyn_cast<Undefined>(s))
    pendingAliasReferences[savedName] = undefined->refState;
  else if (auto *dylib = dyn_cast<DylibSymbol>(s)) {
    pendingAliasReferences[savedName] = dylib->getRefState();
    dylib->unreference();
  }

  if (isa<Defined>(s) || isa<AliasSymbol>(s))
    return;

  auto saveDirectProvider = [&](Symbol *provider) {
    if (pendingAliasDirectProviders.try_emplace(savedName, provider).second)
      pendingAliasProviderOrder.push_back(savedName);
  };

  // A lazy archive entry may already occupy the name when the N_INDR is
  // parsed. Preserve an ordinary local provider for the fixed-VM override
  // decision below, but leave a previous N_INDR archive member unselected.
  if (auto *lazy = dyn_cast<LazyArchive>(s)) {
    auto isDirect = isDirectArchiveSymbol(lazy->getSymbol(), savedName);
    if (isDirect && *isDirect)
      saveDirectProvider(
          make<LazyArchive>(lazy->getFile(), lazy->getSymbol()));
    else if (!isDirect) {
      lazy->fetchArchiveMember();
      s = find(savedName);
      if (isa<Defined>(s))
        return;
    }
  } else if (auto *lazy = dyn_cast<LazyObject>(s)) {
    auto isDirect = isDirectSymbol(lazy->getFile()->mb, savedName);
    if (isDirect && *isDirect)
      saveDirectProvider(make<LazyObject>(*lazy->getFile(), savedName));
    else if (!isDirect) {
      extractLazyObject(lazy, savedName);
      s = find(savedName);
      if (isa<Defined>(s))
        return;
    }
  }

  replaceSymbol<AliasSymbol>(s, file, savedName, savedTarget,
                             isPrivateExtern);
}

bool SymbolTable::resolvePendingAliasProviders() {
  bool fetchedAny = false;
  bool fetchedThisPass;
  do {
    fetchedThisPass = false;
    // Preserve lazy registration order. Fetching one provider may make an
    // earlier provider eligible, so repeat until the ordered scan is stable.
    for (size_t i = 0; i < pendingAliasProviderOrder.size(); ++i) {
      StringRef name = pendingAliasProviderOrder[i];
      auto providerIt = pendingAliasDirectProviders.find(name);
      auto alias = pendingAliases.find(name);
      if (providerIt == pendingAliasDirectProviders.end() ||
          alias == pendingAliases.end() ||
          !pendingAliasReferences.contains(name))
        continue;

      // A direct definition parsed after the lazy candidate already owns the
      // public name. Do not fetch the queued archive member over it.
      if (auto *publicDefinition = dyn_cast_or_null<Defined>(find(name));
          publicDefinition && !publicDefinition->isFixedVMImport()) {
        pendingAliasDirectProviders.erase(providerIt);
        continue;
      }

      StringRef targetName = alias->second;
      DenseSet<StringRef> seenAliases;
      Defined *target = nullptr;
      while (true) {
        Symbol *targetSymbol = find(targetName);
        if (auto *defined = dyn_cast_or_null<Defined>(targetSymbol)) {
          target = defined;
          break;
        }
        if (!isa_and_nonnull<AliasSymbol>(targetSymbol) ||
            !seenAliases.insert(targetName).second)
          break;
        auto nextAlias = pendingAliases.find(targetName);
        if (nextAlias == pendingAliases.end())
          break;
        targetName = nextAlias->second;
      }
      if (!target || !target->isFixedVMImport())
        continue;

      Symbol *provider = providerIt->second;
      pendingAliasDirectProviders.erase(providerIt);
      if (auto *lazy = dyn_cast<LazyArchive>(provider))
        lazy->fetchArchiveMember();
      else if (auto *lazy = dyn_cast<LazyObject>(provider))
        extractLazyObject(lazy, lazy->getName());
      fetchedAny = fetchedThisPass = true;
    }
  } while (fetchedThisPass);
  if (fetchedAny && !target->isNeXTStatic())
    loadInputs();
  return fetchedAny;
}

Symbol *SymbolTable::addUndefined(CachedHashStringRef hashedName,
                                  InputFile *file,
                                  bool isWeakRef) {
  StringRef name = hashedName.val();
  auto [s, wasInserted] = insert(hashedName, file);

  if (!file)
    referenceSymbol(name);

  auto markFixedVMImportReferenced = [&](Symbol *sym) {
    fixedVMReferences.insert(sym);
    auto it = fixedVMLazySymbols.find(sym);
    if (it == fixedVMLazySymbols.end())
      return;

    if (auto *lazy = dyn_cast<LazyArchive>(it->second))
      lazy->fetchArchiveMember();
    else if (auto *lazy = dyn_cast<LazyObject>(it->second))
      extractLazyObject(lazy, lazy->getName());
    fixedVMLazySymbols.erase(sym);
  };
  RefState refState = isWeakRef ? RefState::Weak : RefState::Strong;
  auto markPendingAliasReferenced = [&](Symbol *sym) {
    auto *alias = dyn_cast<AliasSymbol>(sym);
    if (!alias)
      return false;
    RefState &oldRefState = pendingAliasReferences[alias->getName()];
    oldRefState = std::max(oldRefState, refState);
    return true;
  };

  if (wasInserted)
    replaceSymbol<Undefined>(s, name, file, refState,
                             /*wasBitcodeSymbol=*/false);
  else if (isa<AliasSymbol>(s))
    markPendingAliasReferenced(s);
  else if (auto *lazy = dyn_cast<LazyArchive>(s)) {
    lazy->fetchArchiveMember();
    if (!markPendingAliasReferenced(s))
      if (auto *defined = dyn_cast<Defined>(s);
          defined && defined->isFixedVMImport())
        markFixedVMImportReferenced(s);
  } else if (auto *lazy = dyn_cast<LazyObject>(s)) {
    extractLazyObject(lazy, s->getName());
    if (!markPendingAliasReferenced(s))
      if (auto *defined = dyn_cast<Defined>(s);
          defined && defined->isFixedVMImport())
        markFixedVMImportReferenced(s);
  } else if (auto *dynsym = dyn_cast<DylibSymbol>(s))
    dynsym->reference(refState);
  else if (auto *undefined = dyn_cast<Undefined>(s))
    undefined->refState = std::max(undefined->refState, refState);
  else if (auto *defined = dyn_cast<Defined>(s)) {
    if (defined->isFixedVMImport())
      markFixedVMImportReferenced(s);
  }
  return s;
}

Symbol *SymbolTable::addCommon(CachedHashStringRef name, InputFile *file,
                               uint64_t size, uint32_t align,
                               bool isPrivateExtern) {
  auto [s, wasInserted] = insert(CachedHashStringRef(name), file);

  if (!wasInserted) {
    if (auto *common = dyn_cast<CommonSymbol>(s)) {
      if (size < common->size)
        return s;
    } else if (isa<Defined>(s) || isa<AliasSymbol>(s)) {
      return s;
    }
    // Common symbols take priority over all non-Defined symbols, so in case of
    // a name conflict, we fall through to the replaceSymbol() call below.
  }

  replaceSymbol<CommonSymbol>(s, name.val(), file, size, align,
                              isPrivateExtern);
  return s;
}

Symbol *SymbolTable::addDylib(CachedHashStringRef name, DylibFile *file,
                              bool isWeakDef, bool isTlv) {
  auto [s, wasInserted] = insert(CachedHashStringRef(name), file);

  RefState refState = RefState::Unreferenced;
  if (!wasInserted) {
    if (auto *defined = dyn_cast<Defined>(s)) {
      if (isWeakDef && !defined->isWeakDef())
        defined->overridesWeakDef = true;
    } else if (auto *undefined = dyn_cast<Undefined>(s)) {
      refState = undefined->refState;
    } else if (auto *dysym = dyn_cast<DylibSymbol>(s)) {
      refState = dysym->getRefState();
    }
  }

  bool isDynamicLookup = file == nullptr;
  if (wasInserted || isa<Undefined>(s) ||
      (isa<DylibSymbol>(s) &&
       ((!isWeakDef && s->isWeakDef()) ||
        (!isDynamicLookup && cast<DylibSymbol>(s)->isDynamicLookup())))) {
    if (auto *dynsym = dyn_cast<DylibSymbol>(s))
      dynsym->unreference();
    replaceSymbol<DylibSymbol>(s, file, name.val(), isWeakDef, refState, isTlv);
  }

  return s;
}

Symbol *SymbolTable::addDynamicLookup(StringRef name) {
  return addDylib(name, /*file=*/nullptr, /*isWeakDef=*/false, /*isTlv=*/false);
}

Symbol *SymbolTable::addLazyArchive(StringRef name, ArchiveFile *file,
                                    const object::Archive::Symbol &sym) {
  if (auto *alias = dyn_cast_or_null<AliasSymbol>(find(name))) {
    auto isDirect = isDirectArchiveSymbol(sym, name);
    if (!isDirect) {
      // If inspection fails, load the member through the normal path so the
      // object reader can report the underlying error.
      file->fetch(sym);
      return find(name);
    }
    if (*isDirect)
      if (pendingAliasDirectProviders
              .try_emplace(saver().save(name), make<LazyArchive>(file, sym))
              .second)
        pendingAliasProviderOrder.push_back(saver().save(name));
    return alias;
  }

  auto [s, wasInserted] = insert(CachedHashStringRef(name), file);

  if (wasInserted) {
    replaceSymbol<LazyArchive>(s, file, sym);
  } else if (isa<Undefined>(s)) {
    file->fetch(sym);
  } else if (auto *dysym = dyn_cast<DylibSymbol>(s)) {
    if (dysym->isWeakDef()) {
      if (dysym->getRefState() != RefState::Unreferenced)
        file->fetch(sym);
      else
        replaceSymbol<LazyArchive>(s, file, sym);
    }
  } else if (auto *defined = dyn_cast<Defined>(s)) {
    if (defined->isFixedVMImport()) {
      if (fixedVMReferences.contains(s))
        file->fetch(sym);
      else if (!fixedVMLazySymbols.count(s))
        fixedVMLazySymbols[s] = make<LazyArchive>(file, sym);
    }
  }
  return s;
}

Symbol *SymbolTable::addLazyObject(StringRef name, InputFile &file,
                                   bool isIndirectAlias) {
  if (auto *alias = dyn_cast_or_null<AliasSymbol>(find(name))) {
    if (!isIndirectAlias)
      if (pendingAliasDirectProviders
              .try_emplace(saver().save(name), make<LazyObject>(file, name))
              .second)
        pendingAliasProviderOrder.push_back(saver().save(name));
    return alias;
  }

  auto [s, wasInserted] = insert(CachedHashStringRef(name), &file);

  if (wasInserted) {
    replaceSymbol<LazyObject>(s, file, name);
  } else if (isa<Undefined>(s)) {
    if (target->isNeXTStatic())
      extract(file, name);
    else
      referenceSymbol(name);
  } else if (auto *dysym = dyn_cast<DylibSymbol>(s)) {
    if (dysym->isWeakDef()) {
      if (dysym->getRefState() != RefState::Unreferenced) {
        if (target->isNeXTStatic())
          extract(file, name);
        else
          referenceSymbol(name);
      } else {
        replaceSymbol<LazyObject>(s, file, name);
      }
    }
  } else if (auto *defined = dyn_cast<Defined>(s)) {
    if (defined->isFixedVMImport()) {
      if (fixedVMReferences.contains(s)) {
        if (target->isNeXTStatic())
          extract(file, name);
        else
          referenceSymbol(name);
      } else if (!fixedVMLazySymbols.count(s)) {
        fixedVMLazySymbols[s] = make<LazyObject>(file, name);
      }
    }
  }
  return s;
}

Defined *SymbolTable::addSynthetic(StringRef name, InputSection *isec,
                                   uint64_t value, bool isPrivateExtern,
                                   bool includeInSymtab,
                                   bool referencedDynamically) {
  assert(!isec || !isec->getFile()); // See makeSyntheticInputSection().
  Defined *s = addDefined(name, /*file=*/nullptr, isec, value, /*size=*/0,
                          /*isWeakDef=*/false, isPrivateExtern,
                          referencedDynamically, /*noDeadStrip=*/false,
                          /*isWeakDefCanBeHidden=*/false);
  s->includeInSymtab = includeInSymtab;
  return s;
}

enum class Boundary {
  Start,
  End,
};

static Defined *createBoundarySymbol(const Undefined &sym, InputSection *isec,
                                     bool externallyVisible = false) {
  return symtab->addSynthetic(sym.getName(), isec, /*value=*/-1,
                              /*isPrivateExtern=*/!externallyVisible,
                              /*includeInSymtab=*/externallyVisible,
                              /*referencedDynamically=*/false);
}

static void handleSectionBoundarySymbol(const Undefined &sym, StringRef segName,
                                        StringRef sectName, Boundary which,
                                        bool externallyVisible = false) {

  // Attach the symbol to any InputSection that will end up in the right
  // OutputSection -- it doesn't matter which one we pick.
  // Don't bother looking through inputSections for a matching
  // ConcatInputSection -- we need to create ConcatInputSection for
  // non-existing sections anyways, and that codepath works even if we should
  // already have a ConcatInputSection with the right name.

  OutputSection *osec = nullptr;
  InputSection *boundaryIsec = nullptr;
  // This looks for __TEXT,__cstring etc.
  for (SyntheticSection *ssec : syntheticSections)
    if (ssec->segname == segName && ssec->name == sectName) {
      osec = ssec->isec->parent;
      boundaryIsec = ssec->isec;
      break;
    }

  if (!osec) {
    ConcatInputSection *isec = makeSyntheticInputSection(segName, sectName);

    // This runs after markLive() and is only called for Undefineds that are
    // live. Marking the isec live ensures an OutputSection is created that the
    // start/end symbol can refer to.
    assert(sym.isLive());
    assert(isec->live);

    // This runs after gatherInputSections(), so need to explicitly set parent
    // and add to inputSections.
    osec = isec->parent = ConcatOutputSection::getOrCreateForInput(isec);
    boundaryIsec = isec;
    inputSections.push_back(isec);
  }

  if (!externallyVisible)
    boundaryIsec = nullptr;
  if (which == Boundary::Start)
    osec->sectionStartSymbols.push_back(
        createBoundarySymbol(sym, boundaryIsec, externallyVisible));
  else
    osec->sectionEndSymbols.push_back(
        createBoundarySymbol(sym, boundaryIsec, externallyVisible));
}

static void handleSectionBoundarySymbol(const Undefined &sym, StringRef segSect,
                                        Boundary which,
                                        bool externallyVisible = false) {
  auto [segName, sectName] = segSect.split('$');
  handleSectionBoundarySymbol(sym, segName, sectName, which, externallyVisible);
}

static void handleSegmentBoundarySymbol(const Undefined &sym, StringRef segName,
                                        Boundary which,
                                        bool externallyVisible = false) {
  OutputSegment *seg = getOrCreateOutputSegment(segName);
  if (which == Boundary::Start)
    seg->segmentStartSymbols.push_back(
        createBoundarySymbol(sym, /*isec=*/nullptr, externallyVisible));
  else
    seg->segmentEndSymbols.push_back(
        createBoundarySymbol(sym, /*isec=*/nullptr, externallyVisible));
}

static bool handleNeXTPreloadBoundarySymbol(const Undefined &sym,
                                            StringRef name) {
  if (config->outputType != llvm::MachO::MH_PRELOAD || !target->isNeXTStatic())
    return false;

  Boundary which;
  if (name.ends_with("__begin")) {
    name = name.drop_back(sizeof("__begin") - 1);
    which = Boundary::Start;
  } else if (name.ends_with("__end")) {
    name = name.drop_back(sizeof("__end") - 1);
    which = Boundary::End;
  } else {
    return false;
  }

  // The NeXT ldsyms spellings concatenate the segment name, section name,
  // and boundary suffix. Check longer segment names first.
  constexpr const char *segmentNames[] = {"__DATA_CONST", "__LINKEDIT",
                                          "__TEXT", "__DATA", "__LLVM"};
  for (const char *segment : segmentNames) {
    StringRef segName(segment);
    if (!name.consume_front(segName))
      continue;
    if (name.empty()) {
      handleSegmentBoundarySymbol(sym, segName, which,
                                  /*externallyVisible=*/true);
      return true;
    }
    handleSectionBoundarySymbol(sym, segName, name, which,
                                /*externallyVisible=*/true);
    return true;
  }
  return false;
}

// Try to find a definition for an undefined symbol.
// Returns true if a definition was found and no diagnostics are needed.
static bool recoverFromUndefinedSymbol(const Undefined &sym) {
  // Handle start/end symbols.
  StringRef name = sym.getName();
  if (name.consume_front("section$start$")) {
    handleSectionBoundarySymbol(sym, name, Boundary::Start);
    return true;
  }
  if (name.consume_front("section$end$")) {
    handleSectionBoundarySymbol(sym, name, Boundary::End);
    return true;
  }
  if (name.consume_front("segment$start$")) {
    handleSegmentBoundarySymbol(sym, name, Boundary::Start);
    return true;
  }
  if (name.consume_front("segment$end$")) {
    handleSegmentBoundarySymbol(sym, name, Boundary::End);
    return true;
  }
  if (handleNeXTPreloadBoundarySymbol(sym, sym.getName()))
    return true;

  // Leave dtrace symbols, since we will handle them when we do the relocation
  if (name.starts_with("___dtrace_"))
    return true;

  // Handle -U.
  if (config->explicitDynamicLookups.contains(sym.getName())) {
    symtab->addDynamicLookup(sym.getName());
    return true;
  }

  // Handle -undefined.
  if (config->undefinedSymbolTreatment ==
          UndefinedSymbolTreatment::dynamic_lookup ||
      config->undefinedSymbolTreatment == UndefinedSymbolTreatment::suppress) {
    symtab->addDynamicLookup(sym.getName());
    return true;
  }

  // We do not return true here, as we still need to print diagnostics.
  if (config->undefinedSymbolTreatment == UndefinedSymbolTreatment::warning)
    symtab->addDynamicLookup(sym.getName());

  return false;
}

namespace {
struct UndefinedDiag {
  struct SectionAndOffset {
    const InputSection *isec;
    uint64_t offset;
  };

  std::vector<SectionAndOffset> codeReferences;
  std::vector<std::string> otherReferences;
};

MapVector<const Undefined *, UndefinedDiag> undefs;
} // namespace

void SymbolTable::reportDuplicateSymbols() {
  std::vector<DuplicateSymbolDiag> diags;
  for (Shard &shard : shards) {
    diags.insert(diags.end(), shard.dupSymDiags.begin(),
                 shard.dupSymDiags.end());
    shard.dupSymDiags.clear();
  }
  // Every duplicate diagnostic has a unique EventKey, so unstable sort is fine.
  llvm::sort(diags, [](const DuplicateSymbolDiag &a,
                       const DuplicateSymbolDiag &b) { return a.key < b.key; });
  for (const auto &duplicate : diags) {
    if (!config->deadStripDuplicates || duplicate.sym->isLive()) {
      StringRef name = duplicate.sym->getName();
      std::string srcLoc1 =
          duplicate.isec1
              ? duplicate.isec1->getSourceLocation(duplicate.value1, name)
              : "";
      std::string srcLoc2 =
          duplicate.isec2
              ? duplicate.isec2->getSourceLocation(duplicate.value2, name)
              : "";
      std::string message =
          "duplicate symbol: " + toString(*duplicate.sym) + "\n>>> defined in ";
      if (!srcLoc1.empty())
        message += srcLoc1 + "\n>>>            ";
      message += toString(duplicate.file1) + "\n>>> defined in ";
      if (!srcLoc2.empty())
        message += srcLoc2 + "\n>>>            ";
      error(message + toString(duplicate.file2));
    }
  }
}

void macho::reportPendingDuplicateSymbols() {
  symtab->reportDuplicateSymbols();
}

// Check whether the definition name def is a mangled function name that matches
// the reference name ref.
static bool canSuggestExternCForCXX(StringRef ref, StringRef def) {
  llvm::ItaniumPartialDemangler d;
  std::string name = def.str();
  if (d.partialDemangle(name.c_str()))
    return false;
  char *buf = d.getFunctionName(nullptr, nullptr);
  if (!buf)
    return false;
  bool ret = ref == buf;
  free(buf);
  return ret;
}

// Suggest an alternative spelling of an "undefined symbol" diagnostic. Returns
// the suggested symbol, which is either in the symbol table, or in the same
// file of sym.
static const Symbol *getAlternativeSpelling(const Undefined &sym,
                                            std::string &preHint,
                                            std::string &postHint) {
  DenseMap<StringRef, const Symbol *> map;
  if (sym.getFile() && sym.getFile()->kind() == InputFile::ObjKind) {
    // Build a map of local defined symbols.
    for (const Symbol *s : sym.getFile()->symbols)
      if (auto *defined = dyn_cast_or_null<Defined>(s))
        if (!defined->isExternal())
          map.try_emplace(s->getName(), s);
  }

  auto suggest = [&](StringRef newName) -> const Symbol * {
    // If defined locally.
    if (const Symbol *s = map.lookup(newName))
      return s;

    // If in the symbol table and not undefined.
    if (const Symbol *s = symtab->find(newName))
      if (!isa<Undefined>(s))
        return s;

    return nullptr;
  };

  // This loop enumerates all strings of Levenshtein distance 1 as typo
  // correction candidates and suggests the one that exists as a non-undefined
  // symbol.
  StringRef name = sym.getName();
  for (size_t i = 0, e = name.size(); i != e + 1; ++i) {
    // Insert a character before name[i].
    std::string newName = (name.substr(0, i) + "0" + name.substr(i)).str();
    for (char c = '0'; c <= 'z'; ++c) {
      newName[i] = c;
      if (const Symbol *s = suggest(newName))
        return s;
    }
    if (i == e)
      break;

    // Substitute name[i].
    newName = std::string(name);
    for (char c = '0'; c <= 'z'; ++c) {
      newName[i] = c;
      if (const Symbol *s = suggest(newName))
        return s;
    }

    // Transpose name[i] and name[i+1]. This is of edit distance 2 but it is
    // common.
    if (i + 1 < e) {
      newName[i] = name[i + 1];
      newName[i + 1] = name[i];
      if (const Symbol *s = suggest(newName))
        return s;
    }

    // Delete name[i].
    newName = (name.substr(0, i) + name.substr(i + 1)).str();
    if (const Symbol *s = suggest(newName))
      return s;
  }

  // Case mismatch, e.g. Foo vs FOO.
  for (auto &it : map)
    if (name.equals_insensitive(it.first))
      return it.second;
  for (Symbol *sym : symtab->getSymbols())
    if (!isa<Undefined>(sym) && name.equals_insensitive(sym->getName()))
      return sym;

  // The reference may be a mangled name while the definition is not. Suggest a
  // missing extern "C".
  if (name.starts_with("__Z")) {
    std::string buf = name.str();
    llvm::ItaniumPartialDemangler d;
    if (!d.partialDemangle(buf.c_str()))
      if (char *buf = d.getFunctionName(nullptr, nullptr)) {
        const Symbol *s = suggest((Twine("_") + buf).str());
        free(buf);
        if (s) {
          preHint = ": extern \"C\" ";
          return s;
        }
      }
  } else {
    StringRef nameWithoutUnderscore = name;
    nameWithoutUnderscore.consume_front("_");
    const Symbol *s = nullptr;
    for (auto &it : map)
      if (canSuggestExternCForCXX(nameWithoutUnderscore, it.first)) {
        s = it.second;
        break;
      }
    if (!s)
      for (Symbol *sym : symtab->getSymbols())
        if (canSuggestExternCForCXX(nameWithoutUnderscore, sym->getName())) {
          s = sym;
          break;
        }
    if (s) {
      preHint = " to declare ";
      postHint = " as extern \"C\"?";
      return s;
    }
  }

  return nullptr;
}

static void reportUndefinedSymbol(const Undefined &sym,
                                  const UndefinedDiag &locations,
                                  bool correctSpelling) {
  std::string message = "undefined symbol";
  if (config->archMultiple)
    message += (" for arch " + getArchitectureName(config->arch())).str();
  message += ": " + toString(sym);

  const size_t maxUndefinedReferences = 3;
  size_t i = 0;
  for (const std::string &loc : locations.otherReferences) {
    if (i >= maxUndefinedReferences)
      break;
    message += "\n>>> referenced by " + loc;
    ++i;
  }

  for (const UndefinedDiag::SectionAndOffset &loc : locations.codeReferences) {
    if (i >= maxUndefinedReferences)
      break;
    message += "\n>>> referenced by ";
    std::string src = loc.isec->getSourceLocation(loc.offset);
    if (!src.empty())
      message += src + "\n>>>               ";
    message += loc.isec->getLocation(loc.offset);
    ++i;
  }

  size_t totalReferences =
      locations.otherReferences.size() + locations.codeReferences.size();
  if (totalReferences > i)
    message +=
        ("\n>>> referenced " + Twine(totalReferences - i) + " more times")
            .str();

  if (correctSpelling) {
    std::string preHint = ": ", postHint;
    if (const Symbol *corrected =
            getAlternativeSpelling(sym, preHint, postHint)) {
      message +=
          "\n>>> did you mean" + preHint + toString(*corrected) + postHint;
      if (corrected->getFile())
        message += "\n>>> defined in: " + toString(corrected->getFile());
    }
  }

  if (config->undefinedSymbolTreatment == UndefinedSymbolTreatment::error)
    error(message);
  else if (config->undefinedSymbolTreatment ==
           UndefinedSymbolTreatment::warning)
    warn(message);
  else
    assert(false && "diagnostics make sense for -undefined error|warning only");
}

void macho::reportPendingUndefinedSymbols() {
  // Enable spell corrector for the first 2 diagnostics.
  for (const auto &[i, undef] : llvm::enumerate(undefs))
    reportUndefinedSymbol(*undef.first, undef.second, i < 2);

  // This function is called multiple times during execution. Clear the printed
  // diagnostics to avoid printing the same things again the next time.
  undefs.clear();
}

void macho::treatUndefinedSymbol(const Undefined &sym, StringRef source) {
  if (recoverFromUndefinedSymbol(sym))
    return;

  undefs[&sym].otherReferences.push_back(source.str());
}

void macho::treatUndefinedSymbol(const Undefined &sym, const InputSection *isec,
                                 uint64_t offset) {
  if (recoverFromUndefinedSymbol(sym))
    return;

  undefs[&sym].codeReferences.push_back({isec, offset});
}

std::unique_ptr<SymbolTable> macho::symtab;
