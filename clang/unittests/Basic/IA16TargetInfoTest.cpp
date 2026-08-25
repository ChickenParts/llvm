//===- IA16TargetInfoTest.cpp - IA-16 target metadata tests ---------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "clang/Basic/Diagnostic.h"
#include "clang/Basic/DiagnosticOptions.h"
#include "clang/Basic/TargetInfo.h"
#include "clang/Basic/TargetOptions.h"
#include "llvm/ADT/StringRef.h"
#include "gtest/gtest.h"
#include <optional>

using namespace clang;

namespace {

class IA16TargetInfoTest : public ::testing::Test {
protected:
  IA16TargetInfoTest()
      : Diags(DiagnosticIDs::create(), DiagOpts,
              new IgnoringDiagConsumer()) {}

  std::optional<unsigned> getCacheLineSize(llvm::StringRef CPU) {
    TargetOptions Opts;
    Opts.Triple = "ia16-none-elf";
    Opts.CPU = CPU.str();
    IntrusiveRefCntPtr<TargetInfo> Target(
        TargetInfo::CreateTargetInfo(Diags, Opts));
    EXPECT_TRUE(Target) << "failed to create IA-16 target for " << CPU.str();
    if (!Target)
      return std::nullopt;
    return Target->getCPUCacheLineSize();
  }

  void expectCacheLineSize(llvm::StringRef CPU, unsigned Expected) {
    std::optional<unsigned> Size = getCacheLineSize(CPU);
    ASSERT_TRUE(Size.has_value()) << CPU.str();
    EXPECT_EQ(*Size, Expected) << CPU.str();
  }

  DiagnosticOptions DiagOpts;
  DiagnosticsEngine Diags;
};

TEST_F(IA16TargetInfoTest, CacheLineMetadataCoversEveryAcceptedCPUFloor) {
  for (const char *CPU : {"8086", "80186", "80286", "v20", "v30"})
    EXPECT_FALSE(getCacheLineSize(CPU).has_value()) << CPU;

  expectCacheLineSize("i386", 16);
  expectCacheLineSize("80386", 16);
  expectCacheLineSize("i486", 16);
  expectCacheLineSize("80486", 16);
  expectCacheLineSize("i586", 32);
  expectCacheLineSize("80586", 32);
  expectCacheLineSize("pentium", 32);
  expectCacheLineSize("pentium-mmx", 32);
  expectCacheLineSize("pentium_mmx", 32);
}

} // namespace
