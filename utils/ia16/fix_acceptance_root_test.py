#!/usr/bin/env python3
"""Correct the generated COMDEF regression to test the representable maximum.

OMF communal leaves are at most 32 bits, so the product of the two far-communal
leaves is representable in uint64_t. The compile fix still needs an unsigned
implementation, but the regression must verify exact maximum-size parsing
rather than claim that the wire format can encode a larger product.
"""
from pathlib import Path

path = Path("llvm/unittests/Object/OMFObjectFileTest.cpp")
text = path.read_text()
old = r'''TEST(OMFObjectFileTest, RejectsFarCommunalSizeOverflow) {
  SmallVector<char, 64> Bytes;
  const uint8_t Header[] = {1, 'x'};
  appendRecord(Bytes, THEADR, Header);
  const uint8_t Communal[] = {
      1, 'x', 0, 0x61, 0x88, 0xff, 0xff, 0xff, 0xff,
      0x88, 0xff, 0xff, 0xff, 0xff};
  appendRecord(Bytes, COMDEF, Communal);
  const uint8_t End[] = {0};
  appendRecord(Bytes, MODEND, End);

  MemoryBufferRef Buffer(StringRef(Bytes.data(), Bytes.size()), "overflow.omf");
  auto Obj = OMFObjectFile::create(Buffer);
  ASSERT_FALSE(Obj);
  EXPECT_EQ(toString(Obj.takeError()), "COMDEF size overflows 64 bits");
}
'''
new = r'''TEST(OMFObjectFileTest, ParsesMaximumFarCommunalSize) {
  SmallVector<char, 64> Bytes;
  const uint8_t Header[] = {1, 'x'};
  appendRecord(Bytes, THEADR, Header);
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
'''
if text.count(old) != 1:
    raise SystemExit("generated OMF unit-test block did not match exactly")
path.write_text(text.replace(old, new, 1))
