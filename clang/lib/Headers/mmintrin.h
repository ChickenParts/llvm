/*===---- mmintrin.h - Select the appropriate MMX intrinsic surface -------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===----------------------------------------------------------------------===
 */

/*
 * Modern LLVM implements the historical __m64 API with SSE2.  Preserve that
 * default, but use real MMX on pre-SSE2 retro targets and an IA-16-specific
 * fixed-width implementation where C int is 16 bits.
 */
#if defined(__ia16__)
#include <__mmintrin_ia16.h>
#elif defined(__MMX__) && !defined(__SSE2__)
#include <__mmintrin_legacy.h>
#else
#include <__mmintrin_sse2.h>
#endif
