//===--- SemaDeclAttr.cpp - Declaration Attribute Handling ----------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream-sized implementation in SemaDeclAttr.inc. Interpose only
// on scalar_storage_order's unsupported enum argument so malformed spellings
// are hard errors, matching GCC, without changing diagnostics for unrelated
// attributes.
//
//===----------------------------------------------------------------------===//

#pragma push_macro("warn_attribute_type_not_supported")
#undef warn_attribute_type_not_supported
#define warn_attribute_type_not_supported                                   \
  _Pragma("pop_macro(\"warn_attribute_type_not_supported\")")            \
      err_scalar_storage_order_argument_not_supported
#pragma push_macro("warn_attribute_type_not_supported")
#undef warn_attribute_type_not_supported

#pragma push_macro("handleScalarStorageOrderAttr")
#undef handleScalarStorageOrderAttr
#define handleScalarStorageOrderAttr                                        \
  _Pragma("pop_macro(\"warn_attribute_type_not_supported\")")            \
  _Pragma("pop_macro(\"handleScalarStorageOrderAttr\")")                 \
      handleScalarStorageOrderAttr

#include "SemaDeclAttr.inc"
