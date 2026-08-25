/*===---- mmintrin.h - MMX intrinsics --------------------------------------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===-----------------------------------------------------------------------===
 */

#ifndef __MMINTRIN_H
#if defined(__ia16__) || defined(__IA16__)
#define __MMINTRIN_H
#include <x86intrin.h>
#else
#include <__mmintrin_x86.h>
#endif
#endif /* __MMINTRIN_H */
