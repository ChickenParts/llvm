//===- LEWriter.h ------------------------------------------------*- C++
//-*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLD_COFF_LEWRITER_H
#define LLD_COFF_LEWRITER_H

#include "llvm/Support/Error.h"
#include <cstdint>
#include <optional>
#include <string>
#include <variant>
#include <vector>

namespace lld::coff::le {
struct Object {
  uint32_t flags = 0;
  uint32_t virtualSize = 0;
  uint32_t base = 0;
  std::vector<uint8_t> contents;
};

struct Entry {
  uint16_t ordinal = 0;
  uint16_t object = 0;
  uint32_t offset = 0;
  std::string name;
};

struct Import {
  std::string module;
  std::variant<std::string, uint32_t> entry;
};

struct Fixup {
  uint16_t object = 0;
  uint32_t offset = 0;
  bool relative = false;
  uint16_t targetObject = 0;
  uint32_t targetOffset = 0;
  std::optional<Import> import;
  int32_t addend = 0;
};

struct Image {
  std::string moduleName;
  std::string description;
  bool dynamic = false;
  uint16_t deviceId = 0;
  uint16_t ddkVersion = 0;
  std::vector<Object> objects;
  std::vector<Entry> entries;
  std::vector<Fixup> fixups;
  std::vector<uint8_t> versionResource;
};

llvm::Expected<std::vector<uint8_t>> write(const Image &image);
} // namespace lld::coff::le

#endif // LLD_COFF_LEWRITER_H
