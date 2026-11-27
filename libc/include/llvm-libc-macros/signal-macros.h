//===-- Definition of signal number macros --------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef LLVM_LIBC_MACROS_SIGNAL_MACROS_H
#define LLVM_LIBC_MACROS_SIGNAL_MACROS_H

#if defined(LIBC_TARGET_OS_IS_DOS32)
#include "dos/signal-macros.h"
#elif defined(__linux__)
#include "linux/signal-macros.h"
#elif defined(__APPLE__)
#include "darwin/signal-macros.h"
#elif defined(__MSDOS__) && defined(__i386__) && !defined(__ia16__) &&        \
    !defined(__DJGPP__)
#include "dos/signal-macros.h"
#elif defined(__NVPTX__) || defined(__AMDGPU__) || defined(__SPIRV__)
#include "gpu/signal-macros.h"
#endif

#endif // LLVM_LIBC_MACROS_SIGNAL_MACROS_H
