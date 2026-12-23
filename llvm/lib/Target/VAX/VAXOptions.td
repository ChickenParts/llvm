//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

include "llvm/Option/LibraryOptions.td"

def VAXOptions : OptionsStruct<prefix = "vax-">;

defm : ValueField<"vax-constant-mul-threshold", "int", "14",
  "Maximum number of instructions for constant multiplication lowering">;
defm : ValueField<"vax-ssection-threshold", "unsigned", "0",
  "Small data and bss section threshold size">;
