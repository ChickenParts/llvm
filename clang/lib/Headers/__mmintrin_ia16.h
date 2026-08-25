/*===---- __mmintrin_ia16.h - IA-16 MMX implementation selector -----------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===----------------------------------------------------------------------===
 */

/*
 * The implementation uses GNU vector compound literals.  In this context the
 * token appears inside a cast where Clang's __extension__ keyword is not valid;
 * make it an empty preprocessing marker for the duration of the internal
 * header, then restore the normal keyword spelling for user code.
 */
#define __extension__
#include <__mmintrin_ia16_impl.h>
#undef __extension__
