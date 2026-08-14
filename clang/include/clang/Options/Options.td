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

include "OptionsBase.td"

// GCC exposes -fsso-struct through the driver. Exact driver aliases avoid a
// special-case in ToolChains/Clang.cpp while the joined cc1 spelling below owns
// value validation and CompilerInvocation marshalling.
def fsso_struct_big_endian : Flag<["-"], "fsso-struct=big-endian">,
  Group<f_Group>, Visibility<[ClangOption]>, Flags<[HelpHidden]>,
  Alias<Xclang>, AliasArgs<["-fsso-struct=big-endian"]>;
def fsso_struct_little_endian : Flag<["-"], "fsso-struct=little-endian">,
  Group<f_Group>, Visibility<[ClangOption]>, Flags<[HelpHidden]>,
  Alias<Xclang>, AliasArgs<["-fsso-struct=little-endian"]>;
def fsso_struct_native : Flag<["-"], "fsso-struct=native">,
  Group<f_Group>, Visibility<[ClangOption]>, Flags<[HelpHidden]>,
  Alias<Xclang>, AliasArgs<["-fsso-struct=native"]>;

def fsso_struct_EQ : Joined<["-"], "fsso-struct=">, Group<f_Group>,
  Visibility<[CC1Option]>,
  HelpText<"Set the default scalar storage order for structures and unions">,
  Values<"big-endian,little-endian,native">,
  NormalizedValuesScope<"ScalarStorageOrderKind">,
  NormalizedValues<["BigEndian", "LittleEndian", "Native"]>,
  MarshallingInfoEnum<LangOpts<"ScalarStorageOrder">,
                      "ScalarStorageOrderKind::Native">;
