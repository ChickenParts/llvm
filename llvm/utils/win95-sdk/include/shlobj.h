// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_SHLOBJ_H
#define __WIN95_SDK_SHLOBJ_H
#include <windef.h>
// Shell item ID list ABI used by legacy shell interfaces.
#ifndef _ITEMIDLIST_DEFINED
#define _ITEMIDLIST_DEFINED
#pragma pack(push, 1)
typedef struct _SHITEMID {
  USHORT cb;
  BYTE abID[1];
} SHITEMID;
typedef struct _ITEMIDLIST {
  SHITEMID mkid;
} ITEMIDLIST, *LPITEMIDLIST;
#pragma pack(pop)
typedef const ITEMIDLIST *LPCITEMIDLIST;
#endif
#endif
