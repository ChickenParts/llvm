//===-- stdbool.h - Boolean definitions for classic Mac 68K -----*- C -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_UTILS_MAC68K_INCLUDE_STDBOOL_H
#define LLVM_UTILS_MAC68K_INCLUDE_STDBOOL_H

#if !defined(__cplusplus) &&                                              \
    (!defined(__STDC_VERSION__) || __STDC_VERSION__ < 202311L)
#define bool _Bool
#define true 1
#define false 0
#endif

#define __bool_true_false_are_defined 1

#endif
