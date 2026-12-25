// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_KNOWNFOLDERS_H
#define __WIN95_SDK_KNOWNFOLDERS_H
#include <windef.h>
typedef GUID KNOWNFOLDERID;
// Known folders are a post-Win95 interface; the identifier is a stable ABI
// value.
static const KNOWNFOLDERID FOLDERID_LocalAppData = {
    0xf1b32785,
    0x6fba,
    0x4fcf,
    {0x9d, 0x55, 0x7b, 0x8e, 0x7f, 0x15, 0x70, 0x91}};
#endif
