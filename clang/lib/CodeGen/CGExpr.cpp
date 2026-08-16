//===--- CGExpr.cpp - Emit LLVM Code from Expressions ---------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//
//
// Keep the upstream-sized implementation in CGExpr.inc. The adjacent textual
// fragments contain the narrowly scoped scalar_storage_order helpers and macro
// interposition needed while the implementation remains split for rebasing.
//
//===----------------------------------------------------------------------===//

#include "ScalarStorageOrderCGExprPreamble.inc"
#include "ScalarStorageOrderCGExprRange.inc"
#include "ScalarStorageOrderCGExprLoad.inc"
#include "ScalarStorageOrderCGExprStore.inc"
#include "ScalarStorageOrderCGExprLoadMacros.inc"
#include "ScalarStorageOrderCGExprStoreMacros.inc"
#include "ScalarStorageOrderCGExprFieldMacros.inc"
#include "CGExpr.inc"
#include "ScalarStorageOrderCGExprCleanup.inc"
