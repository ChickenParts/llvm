//===- MBRLayout.cpp - BIOS partition-table layout ------------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#include "MBRLayout.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/StringRef.h"
#include <algorithm>
#include <cstdint>

using namespace llvm;
using namespace llvm::ia16boot;

namespace {
Error invalid(const Twine &Message) {
  return createStringError(inconvertibleErrorCode(), Message);
}
Error checkKeys(const json::Object &Obj, ArrayRef<StringRef> Allowed) {
  for (const auto &KV : Obj)
    if (!is_contained(Allowed, StringRef(KV.first)))
      return invalid(Twine("unknown field: ") + StringRef(KV.first));
  return Error::success();
}
Expected<uint64_t> integer(const json::Object &Obj, StringRef Key,
                           uint64_t Max) {
  auto V = Obj.getInteger(Key);
  if (!V || *V < 0 || uint64_t(*V) > Max)
    return invalid(Twine("field '") + Key +
                   "' must be an unsigned integer in range");
  return uint64_t(*V);
}
void put32(uint8_t *Out, uint32_t V) {
  for (unsigned I = 0; I < 4; ++I)
    Out[I] = uint8_t(V >> (8 * I));
}
void putCHS(uint8_t *Out, uint64_t LBA) {
  uint64_t Cylinder = LBA / (255 * 63);
  if (Cylinder > 1023) {
    Out[0] = 0xfe;
    Out[1] = 0xff;
    Out[2] = 0xff;
    return;
  }
  Out[0] = uint8_t((LBA / 63) % 255);
  Out[1] = uint8_t((LBA % 63 + 1) | ((Cylinder >> 2) & 0xc0));
  Out[2] = uint8_t(Cylinder);
}
} // namespace

Expected<MBRLayout> llvm::ia16boot::parseMBRLayout(const json::Object &Obj) {
  if (Error E = checkKeys(Obj, {"format", "disk_signature", "partitions"}))
    return std::move(E);
  if (Obj.getString("format") != "mbr")
    return invalid("format must be 'mbr'");
  auto Signature = integer(Obj, "disk_signature", UINT32_MAX);
  if (!Signature)
    return Signature.takeError();
  const json::Array *Partitions = Obj.getArray("partitions");
  if (!Partitions || Partitions->size() > 4)
    return invalid("partitions must be an array of at most four entries");
  MBRLayout Result;
  put32(Result.Tail.data(), uint32_t(*Signature));
  json::Array ReportEntries;
  struct Range {
    uint64_t Begin, End;
  };
  SmallVector<Range, 4> Ranges;
  unsigned Active = 0;
  for (const json::Value &Item : *Partitions) {
    const json::Object *P = Item.getAsObject();
    if (!P)
      return invalid("partition must be an object");
    if (Error E =
            checkKeys(*P, {"bootable", "type", "first_lba", "sector_count"}))
      return std::move(E);
    auto Bootable = P->getBoolean("bootable");
    if (!Bootable)
      return invalid("partition bootable must be a boolean");
    auto Type = integer(*P, "type", UINT8_MAX);
    if (!Type)
      return Type.takeError();
    auto First = integer(*P, "first_lba", UINT32_MAX);
    if (!First)
      return First.takeError();
    auto Count = integer(*P, "sector_count", UINT32_MAX);
    if (!Count)
      return Count.takeError();
    if (!*Type || !*First || !*Count ||
        *First + *Count > uint64_t(UINT32_MAX) + 1)
      return invalid("partition type, first_lba and sector_count must be "
                     "nonzero and fit the LBA space");
    if (*Bootable && ++Active > 1)
      return invalid("at most one partition may be bootable");
    for (const Range &R : Ranges)
      if (*First < R.End && R.Begin < *First + *Count)
        return invalid("partitions overlap");
    Ranges.push_back({*First, *First + *Count});
    uint8_t *Entry = Result.Tail.data() + 6 + 16 * (Ranges.size() - 1);
    Entry[0] = *Bootable ? 0x80 : 0;
    putCHS(Entry + 1, *First);
    Entry[4] = uint8_t(*Type);
    putCHS(Entry + 5, *First + *Count - 1);
    put32(Entry + 8, uint32_t(*First));
    put32(Entry + 12, uint32_t(*Count));
    ReportEntries.push_back(
        json::Object{{"bootable", *Bootable},
                     {"type", *Type},
                     {"first_lba", *First},
                     {"sector_count", *Count},
                     {"source", "json"},
                     {"chs_source", "generated"},
                     {"first_chs", json::Array{Entry[1], Entry[2], Entry[3]}},
                     {"last_chs", json::Array{Entry[5], Entry[6], Entry[7]}}});
  }
  Result.Report =
      json::Object{{"format", "mbr"},
                   {"disk_signature",
                    json::Object{{"value", *Signature}, {"source", "json"}}},
                   {"partitions", std::move(ReportEntries)},
                   {"signature_source", "generated"}};
  return Result;
}
