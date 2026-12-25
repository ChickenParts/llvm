// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_CTYPE_H
#define __WIN95_SDK_CTYPE_H
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) int __cdecl isalnum(int character);
__declspec(dllimport) int __cdecl isalpha(int character);
int isblank(int character);
__declspec(dllimport) int __cdecl iscntrl(int character);
__declspec(dllimport) int __cdecl isdigit(int character);
__declspec(dllimport) int __cdecl isgraph(int character);
__declspec(dllimport) int __cdecl islower(int character);
__declspec(dllimport) int __cdecl isprint(int character);
__declspec(dllimport) int __cdecl ispunct(int character);
__declspec(dllimport) int __cdecl isspace(int character);
__declspec(dllimport) int __cdecl isupper(int character);
__declspec(dllimport) int __cdecl isxdigit(int character);
__declspec(dllimport) int __cdecl tolower(int character);
__declspec(dllimport) int __cdecl toupper(int character);
#ifdef __cplusplus
}
#endif
#endif
