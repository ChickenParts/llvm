/*===---- x86intrin.h - X86 intrinsics -------------------------------------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===-----------------------------------------------------------------------===
 */

#ifndef __X86INTRIN_H
#define __X86INTRIN_H

#if defined(__ia16__) || defined(__IA16__)

/*
 * IA-16 has target-native scalar system and MMX implementations.  The MMX
 * surface stays visible even when the translation unit's default CPU is
 * scalar, so target("mmx") functions do not require global -mmmx.
 */
#include <ia16intrin.h>
#include <ia16mmintrin.h>

#else

#include <ia32intrin.h>

#include <immintrin.h>

#include <prfchwintrin.h>

#include <ammintrin.h>

#include <fma4intrin.h>

#include <xopintrin.h>

#include <tbmintrin.h>

#include <lwpintrin.h>

#include <mwaitxintrin.h>

#include <clzerointrin.h>

#include <rdpruintrin.h>

#endif /* IA-16 */

#endif /* __X86INTRIN_H */
