//===- FATLayout.cpp - FAT BIOS parameter block layout --------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#include "FATLayout.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringRef.h"
#include "llvm/Support/Endian.h"
#include <algorithm>
#include <cstdint>
#include <optional>
#include <string>

using namespace llvm;
using namespace llvm::ia16boot;

namespace {
enum class FATType { FAT12, FAT16, FAT32 };

struct Field {
  uint64_t Value;
  StringRef Source;
};

struct StringField {
  std::string Value;
  StringRef Source;
};

struct FATFields {
  Field BytesPerSector{0, ""};
  Field SectorsPerCluster{0, ""};
  Field ReservedSectorCount{0, ""};
  Field FATCount{0, ""};
  Field RootEntryCount{0, ""};
  Field TotalSectorCount{0, ""};
  Field MediaDescriptor{0, ""};
  Field SectorsPerFAT{0, ""};
  Field SectorsPerTrack{0, ""};
  Field HeadCount{0, ""};
  Field HiddenSectorCount{0, ""};
  Field Flags{0, ""};
  Field Version{0, ""};
  Field RootCluster{0, ""};
  Field FSInfoSector{0, ""};
  Field BackupBootSector{0, ""};
  Field DriveNumber{0, ""};
  Field BootSignature{0, ""};
  Field VolumeSerial{0, ""};
  StringField OEMName;
  StringField VolumeLabel;
  StringField FilesystemType;
};

struct ImportedFields {
  FATFields Fields;
  bool HasFAT32BPB = false;
};

Error invalid(const Twine &Message) {
  return createStringError(inconvertibleErrorCode(), Message);
}

StringRef typeName(FATType Type) {
  switch (Type) {
  case FATType::FAT12:
    return "fat12";
  case FATType::FAT16:
    return "fat16";
  case FATType::FAT32:
    return "fat32";
  }
  llvm_unreachable("unknown FAT type");
}

Expected<FATType> parseType(StringRef Name) {
  if (Name == "fat12")
    return FATType::FAT12;
  if (Name == "fat16")
    return FATType::FAT16;
  if (Name == "fat32")
    return FATType::FAT32;
  return invalid("format must be 'fat12', 'fat16', or 'fat32'");
}

Error checkKeys(const json::Object &Obj, ArrayRef<StringRef> Allowed) {
  for (const auto &KV : Obj)
    if (!is_contained(Allowed, StringRef(KV.first)))
      return invalid(Twine("unknown field: ") + StringRef(KV.first));
  return Error::success();
}

Expected<Field> numberField(const json::Object &Obj, StringRef Key,
                            StringRef Path, uint64_t Max, bool Required,
                            std::optional<uint64_t> Default,
                            std::optional<uint64_t> Imported,
                            bool AllowImportOverride = false) {
  if (const json::Value *Raw = Obj.get(Key)) {
    std::optional<int64_t> Parsed = Raw->getAsInteger();
    if (!Parsed || *Parsed < 0 || uint64_t(*Parsed) > Max)
      return invalid(Twine("field '") + Path +
                     "' must be an unsigned integer in range");
    uint64_t Value = uint64_t(*Parsed);
    if (Imported && !AllowImportOverride && Value != *Imported)
      return invalid(Twine("field '") + Path + "' contradicts imported volume");
    return Field{Value, "json"};
  }
  if (Imported)
    return Field{*Imported, "imported"};
  if (Default)
    return Field{*Default, "generated"};
  if (Required)
    return invalid(Twine("missing required field '") + Path + "'");
  return invalid(Twine("field '") + Path + "' has no value");
}

bool isPrintableASCII(StringRef Text) {
  return llvm::all_of(Text,
                      [](unsigned char C) { return C >= 0x20 && C <= 0x7e; });
}

bool isValidVolumeLabel(StringRef Text) {
  if (!isPrintableASCII(Text))
    return false;
  return llvm::none_of(Text, [](char C) {
    return StringRef("\"*+,./:;<=>?[\\]|\x7f").contains(C);
  });
}

Expected<StringField> stringField(const json::Object &Obj, StringRef Key,
                                  StringRef Path, unsigned Width,
                                  StringRef Default,
                                  std::optional<StringRef> Imported,
                                  bool AllowImportOverride,
                                  bool IsVolumeLabel = false) {
  std::string Value;
  StringRef Source;
  if (const json::Value *Raw = Obj.get(Key)) {
    std::optional<StringRef> Parsed = Raw->getAsString();
    if (!Parsed)
      return invalid(Twine("field '") + Path + "' must be a string");
    if (Parsed->size() > Width || !isPrintableASCII(*Parsed) ||
        (IsVolumeLabel && !isValidVolumeLabel(*Parsed)))
      return invalid(Twine("field '") + Path + "' must contain at most " +
                     Twine(Width) + " valid ASCII bytes");
    Value.assign(*Parsed);
    Value.resize(Width, ' ');
    if (Imported && !AllowImportOverride && Value != *Imported)
      return invalid(Twine("field '") + Path + "' contradicts imported volume");
    Source = "json";
  } else if (Imported) {
    Value.assign(*Imported);
    Source = "imported";
  } else {
    if (Default.size() > Width || !isPrintableASCII(Default) ||
        (IsVolumeLabel && !isValidVolumeLabel(Default)))
      return invalid(Twine("invalid generated default for '") + Path + "'");
    Value.assign(Default);
    Value.resize(Width, ' ');
    Source = "generated";
  }
  return StringField{std::move(Value), Source};
}

json::Object fieldReport(uint64_t Value, StringRef Source) {
  return json::Object{{"value", int64_t(Value)}, {"source", Source}};
}

json::Object fieldReport(StringRef Value, StringRef Source) {
  // The JSON report outlives the parsed fields that own the text.
  return json::Object{{"value", Value.str()}, {"source", Source}};
}

uint16_t read16(ArrayRef<uint8_t> Bytes, size_t Offset) {
  return support::endian::read16le(Bytes.data() + Offset);
}

uint32_t read32(ArrayRef<uint8_t> Bytes, size_t Offset) {
  return support::endian::read32le(Bytes.data() + Offset);
}

void write16(std::vector<uint8_t> &Bytes, size_t Offset, uint64_t Value) {
  support::endian::write16le(Bytes.data() + Offset, uint16_t(Value));
}

void write32(std::vector<uint8_t> &Bytes, size_t Offset, uint64_t Value) {
  support::endian::write32le(Bytes.data() + Offset, uint32_t(Value));
}

std::string readString(ArrayRef<uint8_t> Bytes, size_t Offset, size_t Length) {
  return std::string(reinterpret_cast<const char *>(Bytes.data() + Offset),
                     Length);
}

Expected<ImportedFields> readImportedVBR(ArrayRef<uint8_t> Bytes) {
  if (Bytes.size() < 512)
    return invalid("imported boot sector must contain at least 512 bytes");
  if (Bytes[510] != 0x55 || Bytes[511] != 0xaa)
    return invalid("imported boot sector is missing the 0x55AA signature");
  if (!((Bytes[0] == 0xeb && Bytes[2] == 0x90) || Bytes[0] == 0xe9))
    return invalid("imported boot sector has an invalid x86 entry jump");

  ImportedFields Result;
  FATFields &F = Result.Fields;
  const bool FAT32BPB = read16(Bytes, 22) == 0;
  Result.HasFAT32BPB = FAT32BPB;

  F.BytesPerSector = {read16(Bytes, 11), "imported"};
  F.SectorsPerCluster = {Bytes[13], "imported"};
  F.ReservedSectorCount = {read16(Bytes, 14), "imported"};
  F.FATCount = {Bytes[16], "imported"};
  F.RootEntryCount = {read16(Bytes, 17), "imported"};
  uint16_t Total16 = read16(Bytes, 19);
  uint32_t Total32 = read32(Bytes, 32);
  if (Total16 && Total32)
    return invalid(
        "imported BPB has both 16-bit and 32-bit total-sector counts");
  F.TotalSectorCount = {Total16 ? Total16 : Total32, "imported"};
  F.MediaDescriptor = {Bytes[21], "imported"};
  F.SectorsPerFAT = {FAT32BPB ? read32(Bytes, 36) : read16(Bytes, 22),
                     "imported"};
  F.SectorsPerTrack = {read16(Bytes, 24), "imported"};
  F.HeadCount = {read16(Bytes, 26), "imported"};
  F.HiddenSectorCount = {read32(Bytes, 28), "imported"};

  size_t DriveOffset = FAT32BPB ? 64 : 36;
  size_t SignatureOffset = FAT32BPB ? 66 : 38;
  size_t SerialOffset = FAT32BPB ? 67 : 39;
  size_t LabelOffset = FAT32BPB ? 71 : 43;
  size_t TypeOffset = FAT32BPB ? 82 : 54;
  F.DriveNumber = {Bytes[DriveOffset], "imported"};
  F.BootSignature = {Bytes[SignatureOffset], "imported"};
  F.VolumeSerial = {read32(Bytes, SerialOffset), "imported"};
  F.OEMName = {readString(Bytes, 3, 8), "imported"};
  F.VolumeLabel = {readString(Bytes, LabelOffset, 11), "imported"};
  F.FilesystemType = {readString(Bytes, TypeOffset, 8), "imported"};
  if (FAT32BPB) {
    F.Flags = {read16(Bytes, 40), "imported"};
    F.Version = {read16(Bytes, 42), "imported"};
    F.RootCluster = {read32(Bytes, 44), "imported"};
    F.FSInfoSector = {read16(Bytes, 48), "imported"};
    F.BackupBootSector = {read16(Bytes, 50), "imported"};
  }
  return Result;
}

Expected<uint64_t> validateFields(const FATFields &F, FATType Type,
                                  bool ImportedLayout) {
  if (F.BytesPerSector.Value != 512)
    return invalid("bytes_per_sector must be 512");
  uint64_t SPC = F.SectorsPerCluster.Value;
  if (!SPC || SPC > 128 || (SPC & (SPC - 1)))
    return invalid(
        "sectors_per_cluster must be a power of two from 1 through 128");
  if (!F.ReservedSectorCount.Value)
    return invalid("reserved_sector_count must be nonzero");
  if (F.FATCount.Value != 1 && F.FATCount.Value != 2)
    return invalid("fat_count must be 1 or 2");
  if (!F.TotalSectorCount.Value || F.TotalSectorCount.Value > UINT32_MAX)
    return invalid(
        "total_sector_count must be in the range 1 through 4294967295");
  if (!F.SectorsPerFAT.Value)
    return invalid("sectors_per_fat must be nonzero");
  if (Type != FATType::FAT32 && F.SectorsPerFAT.Value > UINT16_MAX)
    return invalid("sectors_per_fat must fit the FAT12/16 16-bit field");
  if (Type == FATType::FAT32 && F.SectorsPerFAT.Value > UINT32_MAX)
    return invalid("sectors_per_fat must fit the FAT32 32-bit field");
  uint64_t Media = F.MediaDescriptor.Value;
  if (Media != 0xf0 && (Media < 0xf8 || Media > 0xff))
    return invalid("media_descriptor must be one of 0xF0 or 0xF8 through 0xFF");

  if (Type == FATType::FAT32) {
    if (F.RootEntryCount.Value != 0)
      return invalid("root_entry_count must be zero for FAT32");
    uint64_t Flags = F.Flags.Value;
    if (Flags & 0xff70)
      return invalid("FAT32 flags contain reserved bits");
    if ((Flags & 0x80) && (Flags & 0x0f) >= F.FATCount.Value)
      return invalid("FAT32 active FAT index is outside fat_count");
    if (F.Version.Value != 0)
      return invalid("FAT32 version must be zero");
  } else if (!F.RootEntryCount.Value) {
    return invalid("root_entry_count must be nonzero for FAT12/16");
  }

  uint64_t RootDirSectors =
      (F.RootEntryCount.Value * 32 + F.BytesPerSector.Value - 1) /
      F.BytesPerSector.Value;
  uint64_t FATRegionSectors = F.FATCount.Value * F.SectorsPerFAT.Value;
  uint64_t FirstDataSector =
      F.ReservedSectorCount.Value + FATRegionSectors + RootDirSectors;
  if (FirstDataSector >= F.TotalSectorCount.Value)
    return invalid("BPB regions leave no data sectors in the volume");
  uint64_t DataSectors = F.TotalSectorCount.Value - FirstDataSector;
  uint64_t ClusterCount = DataSectors / SPC;
  if (!ClusterCount)
    return invalid("volume has no data clusters");

  FATType DerivedType = ClusterCount < 4085    ? FATType::FAT12
                        : ClusterCount < 65525 ? FATType::FAT16
                                               : FATType::FAT32;
  if (DerivedType != Type)
    return invalid(Twine("cluster count selects ") + typeName(DerivedType) +
                   " but layout declares " + typeName(Type));
  if (ImportedLayout &&
      ((Type == FATType::FAT32) !=
       (F.SectorsPerFAT.Value > UINT16_MAX || F.RootEntryCount.Value == 0)))
    return invalid("imported BPB field layout does not match its FAT type");

  uint64_t EntryCount = ClusterCount + 2;
  uint64_t FATBytes = F.SectorsPerFAT.Value * F.BytesPerSector.Value;
  uint64_t NeededBytes = Type == FATType::FAT12   ? (EntryCount * 3 + 1) / 2
                         : Type == FATType::FAT16 ? EntryCount * 2
                                                  : EntryCount * 4;
  if (FATBytes < NeededBytes)
    return invalid("sectors_per_fat cannot hold the entries required by the "
                   "cluster count");
  if (Type == FATType::FAT32 && ClusterCount + 1 >= 0x0ffffff0)
    return invalid("FAT32 cluster numbers exceed the usable 28-bit range");

  if (Type == FATType::FAT32) {
    uint64_t FSInfo = F.FSInfoSector.Value;
    uint64_t Backup = F.BackupBootSector.Value;
    if (!FSInfo || FSInfo >= F.ReservedSectorCount.Value)
      return invalid("FAT32 fsinfo_sector must be within the reserved region "
                     "and not sector 0");
    if (Backup != 0 && Backup != 6)
      return invalid("FAT32 backup_boot_sector must be 0 or 6");
    if (Backup >= F.ReservedSectorCount.Value && Backup != 0)
      return invalid(
          "FAT32 backup_boot_sector must be within the reserved region");
    if (Backup && Backup == FSInfo)
      return invalid("FAT32 FSInfo and backup boot sectors must be distinct");
    if (F.RootCluster.Value < 2 || F.RootCluster.Value > ClusterCount + 1)
      return invalid("FAT32 root_cluster is outside the data cluster range");
  }
  if (F.DriveNumber.Value != 0 && F.DriveNumber.Value != 0x80)
    return invalid("drive_number must be 0 or 0x80");
  if (F.BootSignature.Value != 0x28 && F.BootSignature.Value != 0x29)
    return invalid("boot_signature must be 0x28 or 0x29");
  if (!isPrintableASCII(F.OEMName.Value) ||
      !isValidVolumeLabel(F.VolumeLabel.Value) ||
      !isPrintableASCII(F.FilesystemType.Value))
    return invalid("imported text fields must contain printable ASCII");
  return ClusterCount;
}

Expected<Field> resolveNumber(const json::Object &Obj, StringRef Key,
                              uint64_t Max, bool Required,
                              std::optional<uint64_t> Default,
                              const Field *Imported,
                              bool AllowImportOverride = false) {
  return numberField(
      Obj, Key, (Twine("bpb.") + Key).str(), Max, Required, Default,
      Imported ? std::optional<uint64_t>(Imported->Value) : std::nullopt,
      AllowImportOverride);
}

Expected<Field> resolveExtendedNumber(const json::Object &Obj, StringRef Key,
                                      uint64_t Max,
                                      std::optional<uint64_t> Default,
                                      const Field *Imported,
                                      bool AllowImportOverride = false) {
  return numberField(
      Obj, Key, (Twine("extended_bpb.") + Key).str(), Max, false, Default,
      Imported ? std::optional<uint64_t>(Imported->Value) : std::nullopt,
      AllowImportOverride);
}

Expected<StringField>
resolveString(const json::Object &Obj, StringRef Key, StringRef Path,
              unsigned Width, StringRef Default, const StringField *Imported,
              bool AllowImportOverride, bool IsVolumeLabel = false) {
  std::optional<StringRef> ImportedValue;
  if (Imported)
    ImportedValue = Imported->Value;
  return stringField(Obj, Key, Path, Width, Default, ImportedValue,
                     AllowImportOverride, IsVolumeLabel);
}

Error checkSectorSize(const std::optional<uint64_t> &VolumeBytes,
                      uint64_t Sectors) {
  if (!VolumeBytes)
    return Error::success();
  if (*VolumeBytes == 0 || *VolumeBytes % 512 != 0)
    return invalid(
        "imported volume byte size must be a nonzero multiple of 512");
  if (*VolumeBytes / 512 != Sectors)
    return invalid(
        "imported volume byte size contradicts BPB total_sector_count");
  return Error::success();
}

void addField(json::Object &Obj, StringRef Key, const Field &Value) {
  Obj[Key] = fieldReport(Value.Value, Value.Source);
}

void addField(json::Object &Obj, StringRef Key, const StringField &Value) {
  Obj[Key] = fieldReport(Value.Value, Value.Source);
}

} // namespace

Expected<FATVBRLayout>
llvm::ia16boot::parseFATVBRLayout(const json::Object &Layout,
                                  ArrayRef<uint8_t> ImportedBootSector,
                                  std::optional<uint64_t> ImportedVolumeBytes) {
  if (Error E =
          checkKeys(Layout, {"format", "oem_name", "bpb", "extended_bpb"}))
    return std::move(E);
  if (!Layout.getString("format"))
    return invalid("missing or invalid field 'format'");
  Expected<FATType> ParsedType = parseType(*Layout.getString("format"));
  if (!ParsedType)
    return ParsedType.takeError();
  FATType Type = *ParsedType;

  const bool HasImportedSector = !ImportedBootSector.empty();
  if (HasImportedSector != ImportedVolumeBytes.has_value())
    return invalid(
        "imported boot sector and volume byte size must be provided together");
  std::optional<ImportedFields> Imported;
  if (HasImportedSector) {
    Expected<ImportedFields> Parsed = readImportedVBR(ImportedBootSector);
    if (!Parsed)
      return Parsed.takeError();
    Imported = std::move(*Parsed);
    if (Imported->HasFAT32BPB != (Type == FATType::FAT32))
      return invalid("format does not match the imported BPB field layout");
  }

  const json::Object Empty;
  const json::Object *BPB = Layout.getObject("bpb");
  if (Layout.get("bpb") && !BPB)
    return invalid("field 'bpb' must be an object");
  if (!BPB) {
    if (!Imported)
      return invalid("missing required object 'bpb'");
    BPB = &Empty;
  }
  const json::Object *Extended = Layout.getObject("extended_bpb");
  if (Layout.get("extended_bpb") && !Extended)
    return invalid("field 'extended_bpb' must be an object");
  if (!Extended)
    Extended = &Empty;

  if (Type == FATType::FAT32) {
    if (Error E = checkKeys(
            *BPB,
            {"bytes_per_sector", "sectors_per_cluster", "reserved_sector_count",
             "fat_count", "root_entry_count", "total_sector_count",
             "media_descriptor", "sectors_per_fat", "sectors_per_track",
             "head_count", "hidden_sector_count", "flags", "version",
             "root_cluster", "fsinfo_sector", "backup_boot_sector"}))
      return std::move(E);
  } else if (Error E = checkKeys(
                 *BPB,
                 {"bytes_per_sector", "sectors_per_cluster",
                  "reserved_sector_count", "fat_count", "root_entry_count",
                  "total_sector_count", "media_descriptor", "sectors_per_fat",
                  "sectors_per_track", "head_count", "hidden_sector_count"})) {
    return std::move(E);
  }
  if (Error E = checkKeys(*Extended,
                          {"drive_number", "boot_signature", "volume_serial",
                           "volume_label", "filesystem_type"}))
    return std::move(E);

  const FATFields *IF = Imported ? &Imported->Fields : nullptr;
  FATFields F;
#define RESOLVE_BPBFIELD(Member, Key, Max, Required)                           \
  do {                                                                         \
    auto V = resolveNumber(*BPB, Key, Max, Required, std::nullopt,             \
                           IF ? &IF->Member : nullptr);                        \
    if (!V)                                                                    \
      return V.takeError();                                                    \
    F.Member = *V;                                                             \
  } while (false)
  RESOLVE_BPBFIELD(BytesPerSector, "bytes_per_sector", UINT16_MAX, true);
  RESOLVE_BPBFIELD(SectorsPerCluster, "sectors_per_cluster", UINT8_MAX, true);
  RESOLVE_BPBFIELD(ReservedSectorCount, "reserved_sector_count", UINT16_MAX,
                   true);
  RESOLVE_BPBFIELD(FATCount, "fat_count", UINT8_MAX, true);
  RESOLVE_BPBFIELD(RootEntryCount, "root_entry_count", UINT16_MAX, true);
  RESOLVE_BPBFIELD(TotalSectorCount, "total_sector_count", UINT32_MAX, true);
  RESOLVE_BPBFIELD(MediaDescriptor, "media_descriptor", UINT8_MAX, true);
  RESOLVE_BPBFIELD(SectorsPerFAT, "sectors_per_fat", UINT32_MAX, true);
  RESOLVE_BPBFIELD(SectorsPerTrack, "sectors_per_track", UINT16_MAX, true);
  RESOLVE_BPBFIELD(HeadCount, "head_count", UINT16_MAX, true);
  RESOLVE_BPBFIELD(HiddenSectorCount, "hidden_sector_count", UINT32_MAX, true);
#undef RESOLVE_BPBFIELD

  if (Type == FATType::FAT32) {
#define RESOLVE_EXT_BPBFIELD(Member, Key, Max, Default)                        \
  do {                                                                         \
    auto V = resolveNumber(*BPB, Key, Max, false, Default,                     \
                           IF ? &IF->Member : nullptr);                        \
    if (!V)                                                                    \
      return V.takeError();                                                    \
    F.Member = *V;                                                             \
  } while (false)
    RESOLVE_EXT_BPBFIELD(Flags, "flags", UINT16_MAX, 0);
    RESOLVE_EXT_BPBFIELD(Version, "version", UINT16_MAX, 0);
    RESOLVE_EXT_BPBFIELD(RootCluster, "root_cluster", UINT32_MAX, 2);
    RESOLVE_EXT_BPBFIELD(FSInfoSector, "fsinfo_sector", UINT16_MAX, 1);
    RESOLVE_EXT_BPBFIELD(BackupBootSector, "backup_boot_sector", UINT16_MAX, 6);
#undef RESOLVE_EXT_BPBFIELD
  }

  auto Drive = resolveExtendedNumber(*Extended, "drive_number", UINT8_MAX, 0,
                                     IF ? &IF->DriveNumber : nullptr);
  if (!Drive)
    return Drive.takeError();
  F.DriveNumber = *Drive;
  auto Signature =
      resolveExtendedNumber(*Extended, "boot_signature", UINT8_MAX, 0x29,
                            IF ? &IF->BootSignature : nullptr);
  if (!Signature)
    return Signature.takeError();
  F.BootSignature = *Signature;
  auto Serial = resolveExtendedNumber(*Extended, "volume_serial", UINT32_MAX, 0,
                                      IF ? &IF->VolumeSerial : nullptr, true);
  if (!Serial)
    return Serial.takeError();
  F.VolumeSerial = *Serial;

  const json::Value *RawOEM = Layout.get("oem_name");
  if (RawOEM && !RawOEM->getAsString())
    return invalid("field 'oem_name' must be a string");
  std::optional<StringRef> ImportedOEM;
  if (IF)
    ImportedOEM = IF->OEMName.Value;
  auto OEM = stringField(Layout, "oem_name", "oem_name", 8, "MSWIN4.1",
                         ImportedOEM, true);
  if (!OEM)
    return OEM.takeError();
  F.OEMName = *OEM;

  auto Label =
      resolveString(*Extended, "volume_label", "extended_bpb.volume_label", 11,
                    "NO NAME", IF ? &IF->VolumeLabel : nullptr, true, true);
  if (!Label)
    return Label.takeError();
  F.VolumeLabel = *Label;
  StringRef DefaultFilesystemType = Type == FATType::FAT12   ? "FAT12"
                                    : Type == FATType::FAT16 ? "FAT16"
                                                             : "FAT32";
  auto FilesystemType = resolveString(
      *Extended, "filesystem_type", "extended_bpb.filesystem_type", 8,
      DefaultFilesystemType, IF ? &IF->FilesystemType : nullptr, false);
  if (!FilesystemType)
    return FilesystemType.takeError();
  F.FilesystemType = *FilesystemType;

  Expected<uint64_t> ClusterCount =
      validateFields(F, Type, Imported.has_value());
  if (!ClusterCount)
    return ClusterCount.takeError();
  if (Error E = checkSectorSize(ImportedVolumeBytes, F.TotalSectorCount.Value))
    return std::move(E);

  const size_t PrefixSize = Type == FATType::FAT32 ? 90 : 62;
  FATVBRLayout Result;
  if (Imported)
    Result.Prefix.assign(ImportedBootSector.begin(),
                         ImportedBootSector.begin() + PrefixSize);
  else
    Result.Prefix.assign(PrefixSize, 0);
  Result.Prefix[0] = 0xeb;
  Result.Prefix[1] = uint8_t(PrefixSize - 2);
  Result.Prefix[2] = 0x90;
  std::copy(F.OEMName.Value.begin(), F.OEMName.Value.end(),
            Result.Prefix.begin() + 3);

  write16(Result.Prefix, 11, F.BytesPerSector.Value);
  Result.Prefix[13] = uint8_t(F.SectorsPerCluster.Value);
  write16(Result.Prefix, 14, F.ReservedSectorCount.Value);
  Result.Prefix[16] = uint8_t(F.FATCount.Value);
  write16(Result.Prefix, 17, F.RootEntryCount.Value);
  bool UseTotal16 = Type != FATType::FAT32 && F.TotalSectorCount.Value < 65536;
  write16(Result.Prefix, 19, UseTotal16 ? F.TotalSectorCount.Value : 0);
  Result.Prefix[21] = uint8_t(F.MediaDescriptor.Value);
  write16(Result.Prefix, 22,
          Type == FATType::FAT32 ? 0 : F.SectorsPerFAT.Value);
  write16(Result.Prefix, 24, F.SectorsPerTrack.Value);
  write16(Result.Prefix, 26, F.HeadCount.Value);
  write32(Result.Prefix, 28, F.HiddenSectorCount.Value);
  write32(Result.Prefix, 32, UseTotal16 ? 0 : F.TotalSectorCount.Value);

  size_t DriveOffset = Type == FATType::FAT32 ? 64 : 36;
  size_t SignatureOffset = Type == FATType::FAT32 ? 66 : 38;
  size_t SerialOffset = Type == FATType::FAT32 ? 67 : 39;
  size_t LabelOffset = Type == FATType::FAT32 ? 71 : 43;
  size_t TypeOffset = Type == FATType::FAT32 ? 82 : 54;
  if (Type == FATType::FAT32) {
    write32(Result.Prefix, 36, F.SectorsPerFAT.Value);
    write16(Result.Prefix, 40, F.Flags.Value);
    write16(Result.Prefix, 42, F.Version.Value);
    write32(Result.Prefix, 44, F.RootCluster.Value);
    write16(Result.Prefix, 48, F.FSInfoSector.Value);
    write16(Result.Prefix, 50, F.BackupBootSector.Value);
  }
  Result.Prefix[DriveOffset] = uint8_t(F.DriveNumber.Value);
  Result.Prefix[SignatureOffset] = uint8_t(F.BootSignature.Value);
  write32(Result.Prefix, SerialOffset, F.VolumeSerial.Value);
  std::copy(F.VolumeLabel.Value.begin(), F.VolumeLabel.Value.end(),
            Result.Prefix.begin() + LabelOffset);
  std::copy(F.FilesystemType.Value.begin(), F.FilesystemType.Value.end(),
            Result.Prefix.begin() + TypeOffset);

  json::Object BPBReport;
  addField(BPBReport, "bytes_per_sector", F.BytesPerSector);
  addField(BPBReport, "sectors_per_cluster", F.SectorsPerCluster);
  addField(BPBReport, "reserved_sector_count", F.ReservedSectorCount);
  addField(BPBReport, "fat_count", F.FATCount);
  addField(BPBReport, "root_entry_count", F.RootEntryCount);
  addField(BPBReport, "total_sector_count", F.TotalSectorCount);
  addField(BPBReport, "media_descriptor", F.MediaDescriptor);
  addField(BPBReport, "sectors_per_fat", F.SectorsPerFAT);
  addField(BPBReport, "sectors_per_track", F.SectorsPerTrack);
  addField(BPBReport, "head_count", F.HeadCount);
  addField(BPBReport, "hidden_sector_count", F.HiddenSectorCount);
  if (Type == FATType::FAT32) {
    addField(BPBReport, "flags", F.Flags);
    addField(BPBReport, "version", F.Version);
    addField(BPBReport, "root_cluster", F.RootCluster);
    addField(BPBReport, "fsinfo_sector", F.FSInfoSector);
    addField(BPBReport, "backup_boot_sector", F.BackupBootSector);
  }

  json::Object ExtendedReport;
  addField(ExtendedReport, "drive_number", F.DriveNumber);
  addField(ExtendedReport, "boot_signature", F.BootSignature);
  addField(ExtendedReport, "volume_serial", F.VolumeSerial);
  addField(ExtendedReport, "volume_label", F.VolumeLabel);
  addField(ExtendedReport, "filesystem_type", F.FilesystemType);
  uint8_t JumpDisplacement = uint8_t(PrefixSize - 2);
  Result.Report = json::Object{
      {"format", typeName(Type)},
      {"format_source", "json"},
      {"prefix_bytes", fieldReport(PrefixSize, "generated")},
      {"entry_jump",
       json::Object{{"value", json::Array{0xeb, JumpDisplacement, 0x90}},
                    {"source", "generated"}}},
      {"oem_name", fieldReport(F.OEMName.Value, F.OEMName.Source)},
      {"cluster_count", fieldReport(*ClusterCount, "generated")},
      {"bpb", std::move(BPBReport)},
      {"extended_bpb", std::move(ExtendedReport)},
      {"vbr_signature_source", "generated"}};
  return Result;
}
