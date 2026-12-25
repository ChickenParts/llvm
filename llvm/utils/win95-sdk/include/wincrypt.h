// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_WINCRYPT_H
#define __WIN95_SDK_WINCRYPT_H
#include <windef.h>
// CryptoAPI provider handles. Provider availability varies across Win95
// installations.
typedef ULONG_PTR HCRYPTPROV;
#define PROV_RSA_FULL 1UL
#define CRYPT_VERIFYCONTEXT 0xf0000000UL
#define CRYPT_SILENT 0x40UL
#endif
