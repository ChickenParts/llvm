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
#include <ia16mmintrin.h>
#else
/* Preserve the ordinary i386/x86-64 implementation without IA-16 branches. */
#include <__mmintrin_x86.h>
#endif

#endif /* __MMINTRIN_H */
