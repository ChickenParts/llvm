//===- X86TargetParserTest.cpp - X86 target parser tests ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/TargetParser/X86TargetParser.h"
#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallVector.h"
#include "gtest/gtest.h"

using namespace llvm;
using namespace llvm::X86;

namespace {

TEST(X86TargetParserTest, IA16NumericCPUAliases) {
  EXPECT_EQ(CK_i386, parseArchX86("80386"));
  EXPECT_EQ(CK_i486, parseArchX86("80486"));
  EXPECT_EQ(CK_i386, parseTuneCPU("80386"));
  EXPECT_EQ(CK_i486, parseTuneCPU("80486"));
  EXPECT_EQ(CK_None, parseArchX86("80386", /*Only64Bit=*/true));
  EXPECT_EQ(CK_None, parseTuneCPU("80486", /*Only64Bit=*/true));

  SmallVector<StringRef, 128> ArchCPUs;
  fillValidCPUArchList(ArchCPUs);
  EXPECT_TRUE(is_contained(ArchCPUs, "80386"));
  EXPECT_TRUE(is_contained(ArchCPUs, "80486"));

  SmallVector<StringRef, 128> TuneCPUs;
  fillValidTuneCPUList(TuneCPUs);
  EXPECT_TRUE(is_contained(TuneCPUs, "80386"));
  EXPECT_TRUE(is_contained(TuneCPUs, "80486"));

  SmallVector<StringRef, 32> CanonicalFeatures;
  SmallVector<StringRef, 32> AliasFeatures;
  getFeaturesForCPU("i386", CanonicalFeatures, /*NeedPlus=*/true);
  getFeaturesForCPU("80386", AliasFeatures, /*NeedPlus=*/true);
  EXPECT_EQ(CanonicalFeatures, AliasFeatures);

  CanonicalFeatures.clear();
  AliasFeatures.clear();
  getFeaturesForCPU("i486", CanonicalFeatures, /*NeedPlus=*/false);
  getFeaturesForCPU("80486", AliasFeatures, /*NeedPlus=*/false);
  EXPECT_EQ(CanonicalFeatures, AliasFeatures);
}

} // namespace
