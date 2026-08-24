//===-- X86IA16.td - IA-16 additions to the X86 target -------*- tablegen -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep fork-specific processor aliases outside the upstream-sized X86.td so
// rebases can update the canonical target description without interleaving
// local records throughout that file.
//
//===----------------------------------------------------------------------===//

include "X86.td"

// Numeric spellings are accepted by the IA-16 frontend and are used by the
// release matrix. Keep them as true backend aliases rather than relying on an
// unknown-CPU fallback to the generic processor.
def : Proc<"80386", [FeatureX87, Feature386],
           [TuningSlowUAMem16, TuningInsertVZEROUPPER]>;
def : Proc<"80486", [FeatureX87, Feature386],
           [TuningSlowUAMem16, TuningInsertVZEROUPPER]>;
