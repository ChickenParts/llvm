//===--- Options.td - Options for clang -----------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream-sized option table in OptionsBase.td and append the
// scalar-storage-order compatibility option here.
//
//===----------------------------------------------------------------------===//

include "clang/Options/OptionsBase.td"

// GCC exposes -fsso-struct through the driver. The joined spelling is visible
// to both the driver and cc1 so arbitrary values are recognized by the driver,
// forwarded intact, and diagnosed by CompilerInvocation's enum normalizer.
def fsso_struct_EQ : Joined<["-"], "fsso-struct=">, Group<f_Group>,
  Visibility<[ClangOption, CC1Option]>,
  HelpText<"Set the default scalar storage order for structures and unions">,
  Values<"big-endian,little-endian,native">,
  NormalizedValuesScope<"ScalarStorageOrderKind">,
  NormalizedValues<["BigEndian", "LittleEndian", "Native"]>,
  MarshallingInfoEnum<LangOpts<"ScalarStorageOrder">,
                      "ScalarStorageOrderKind::Native">;
