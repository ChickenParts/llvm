//===- MBRLayout.h - BIOS partition-table layout ----------------*- C++ -*-===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#ifndef LLVM_TOOLS_LLVM_IA16_BOOT_MBRLAYOUT_H
#define LLVM_TOOLS_LLVM_IA16_BOOT_MBRLAYOUT_H

#include "llvm/Support/Error.h"
#include "llvm/Support/JSON.h"
#include <array>
#include <cstdint>

namespace llvm::ia16boot {
struct MBRLayout {
  std::array<uint8_t, 70> Tail{}; // Sector offsets 440..509.
  json::Object Report;
};
Expected<MBRLayout> parseMBRLayout(const json::Object &Layout);
} // namespace llvm::ia16boot
#endif
