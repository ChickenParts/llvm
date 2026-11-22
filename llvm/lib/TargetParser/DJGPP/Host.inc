//===- llvm/TargetParser/DJGPP/Host.inc -------------------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// This file implements the DJGPP host triple support.
//
//===----------------------------------------------------------------------===//

#include "llvm/Config/config.h"
#include <cstdlib>
#include <string>

using namespace llvm;

static std::string updateTripleOSVersion(std::string Triple) { return Triple; }

std::string sys::getDefaultTargetTriple() {
  std::string Triple = updateTripleOSVersion(LLVM_DEFAULT_TARGET_TRIPLE);
#if defined(LLVM_TARGET_TRIPLE_ENV)
  if (const char *Env = std::getenv(LLVM_TARGET_TRIPLE_ENV))
    Triple = Env;
#endif
  return Triple;
}
