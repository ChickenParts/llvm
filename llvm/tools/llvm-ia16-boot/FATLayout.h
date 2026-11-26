//===- FATLayout.h - FAT BIOS parameter block layout ------------*- C++ -*-===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#ifndef LLVM_TOOLS_LLVM_IA16_BOOT_FATLAYOUT_H
#define LLVM_TOOLS_LLVM_IA16_BOOT_FATLAYOUT_H

#include "llvm/ADT/ArrayRef.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/JSON.h"
#include <cstdint>
#include <optional>
#include <vector>

namespace llvm::ia16boot {
struct FATVBRLayout {
  /// Bytes 0 through 61 for FAT12/16, or 0 through 89 for FAT32. Includes the
  /// short entry jump and BPB/extended BPB; the caller places boot code after
  /// this prefix and writes the 0x55AA sector signature.
  std::vector<uint8_t> Prefix;
  /// Field-level values and their origin (`json`, `imported`, or `generated`).
  json::Object Report;
};

/// Parse and validate a FAT12/16/32 VBR layout.
///
/// Layout uses `format` (`fat12`, `fat16`, or `fat32`), optional `oem_name`,
/// `bpb` fields (`bytes_per_sector`, `sectors_per_cluster`,
/// `reserved_sector_count`, `fat_count`, `root_entry_count`,
/// `total_sector_count`, `media_descriptor`, `sectors_per_fat`,
/// `sectors_per_track`, `head_count`, and `hidden_sector_count`; FAT32 may also
/// specify `flags`, `version`, `root_cluster`, `fsinfo_sector`, and
/// `backup_boot_sector`), and optional `extended_bpb` fields (`drive_number`,
/// `boot_signature`, `volume_serial`, `volume_label`, and `filesystem_type`).
/// A fresh layout must provide the common BPB geometry. FAT32-specific fields
/// and descriptive fields have conventional defaults. When importing a
/// volume, omitted fields are copied from its BPB; explicit numeric values must
/// agree with it. OEM name, volume label, and serial may be overridden after
/// validation.
Expected<FATVBRLayout>
parseFATVBRLayout(const llvm::json::Object &Layout,
                  llvm::ArrayRef<uint8_t> ImportedBootSector = {},
                  std::optional<uint64_t> ImportedVolumeBytes = std::nullopt);
} // namespace llvm::ia16boot

#endif
