// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_OLE2_H
#define __WIN95_SDK_OLE2_H
#include <objbase.h>
#ifdef __cplusplus
extern "C" {
#endif
HRESULT WINAPI OleInitialize(LPVOID reserved);
void WINAPI OleUninitialize(void);
#ifdef __cplusplus
}
#endif
#endif
