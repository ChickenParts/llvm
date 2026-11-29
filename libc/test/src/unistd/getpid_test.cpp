//===-- Unittests for getpid ----------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/unistd/getpid.h"
#include "test/UnitTest/Test.h"

TEST(LlvmLibcGetPidTest, SmokeTest) {
  // getpid always succeeds and remains stable for the process.
  const auto pid = LIBC_NAMESPACE::getpid();
  ASSERT_GT(pid, 0);
  ASSERT_EQ(LIBC_NAMESPACE::getpid(), pid);
}
