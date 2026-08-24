//===-- X86IA16Aliases.td - IA-16 X86 processor aliases -*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

// Numeric spellings are accepted by the IA-16 frontend and used by the release
// matrix. Keep them as real aliases instead of relying on an unknown-CPU
// fallback to the generic processor.
def : Proc<"80386", [FeatureX87, Feature386],
           [TuningSlowUAMem16, TuningInsertVZEROUPPER]>;
def : Proc<"80486", [FeatureX87, Feature386],
           [TuningSlowUAMem16, TuningInsertVZEROUPPER]>;
