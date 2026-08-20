//===- OMFObjectFileTest.cpp ---------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/SmallVector.h"
#include "llvm/Object/OMF.h"
#include "llvm/Support/Error.h"
#include "llvm/Support/MemoryBufferRef.h"
#include "gtest/gtest.h"

using namespace llvm;
using namespace llvm::object::omf;

namespace {

static void appendRecord(SmallVectorImpl<char> &Bytes, uint8_t Type,
                         ArrayRef<uint8_t> Content) {
  uint16_t Length = Content.size() + 1; // Includes the checksum byte.
  Bytes.push_back(Type);
  Bytes.push_back(Length & 0xff);
  Bytes.push_back(Length >> 8);
  for (uint8_t Byte : Content)
    Bytes.push_back(Byte);
  Bytes.push_back(0); // A zero checksum byte disables classic OMF validation.
}

TEST(OMFObjectFileTest, ParsesMaximumFarCommunalSize) {
  SmallVector<char, 64> Bytes;
  const uint8_t Header[] = {1, 'x'};
  appendRecord(Bytes, THEADR, Header);

  // name="x", type index 0, far communal, element size and count both
  // 0xffffffff. The product is representable in uint64_t but not int64_t,
  // which is the acceptance-reported build/correctness boundary.
  const uint8_t Communal[] = {
      1, 'x', 0, 0x61, 0x88, 0xff, 0xff, 0xff, 0xff,
      0x88, 0xff, 0xff, 0xff, 0xff};
  appendRecord(Bytes, COMDEF, Communal);

  const uint8_t End[] = {0};
  appendRecord(Bytes, MODEND, End);

  MemoryBufferRef Buffer(StringRef(Bytes.data(), Bytes.size()), "maximum.omf");
  auto Obj = OMFObjectFile::create(Buffer);
  ASSERT_TRUE(Obj) << toString(Obj.takeError());
  ASSERT_EQ((*Obj)->getExtdefs().size(), 1u);
  EXPECT_TRUE((*Obj)->getExtdefs().front().isFarCommunal);
  EXPECT_EQ((*Obj)->getExtdefs().front().size, 0xfffffffe00000001ULL);
}

} // namespace
