/*===---- __mmintrin_legacy.h - Real MMX implementation selector ----------===
 *
 * Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
 * See https://llvm.org/LICENSE.txt for license information.
 * SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
 *
 *===----------------------------------------------------------------------===
 */

/*
 * The historical header used four tiny vector-construction builtins whose
 * special CodeGen cases were deleted with the public MMX API.  Express those
 * operations directly and retain the instruction builtins for the actual MMX
 * operations.
 */
#define __builtin_ia32_vec_init_v2si(__a, __b)                                \
  __extension__((__v2si){(__a), (__b)})
#define __builtin_ia32_vec_init_v4hi(__a, __b, __c, __d)                      \
  __extension__((__v4hi){(__a), (__b), (__c), (__d)})
#define __builtin_ia32_vec_init_v8qi(__a, __b, __c, __d, __e, __f, __g, __h) \
  __extension__((__v8qi){(__a), (__b), (__c), (__d),                          \
                          (__e), (__f), (__g), (__h)})
#define __builtin_ia32_vec_ext_v2si(__v, __i) ((__v)[(__i)])

#include <__mmintrin_legacy_impl.h>

#undef __builtin_ia32_vec_init_v2si
#undef __builtin_ia32_vec_init_v4hi
#undef __builtin_ia32_vec_init_v8qi
#undef __builtin_ia32_vec_ext_v2si
