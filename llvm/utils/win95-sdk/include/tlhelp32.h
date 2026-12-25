// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_TLHELP32_H
#define __WIN95_SDK_TLHELP32_H
#include <windows.h>
#define TH32CS_SNAPPROCESS 2UL
typedef struct tagPROCESSENTRY32 {
  DWORD dwSize, cntUsage, th32ProcessID;
  ULONG_PTR th32DefaultHeapID;
  DWORD th32ModuleID, cntThreads, th32ParentProcessID;
  LONG pcPriClassBase;
  DWORD dwFlags;
  CHAR szExeFile[MAX_PATH];
} PROCESSENTRY32, *LPPROCESSENTRY32;
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) HANDLE WINAPI CreateToolhelp32Snapshot(DWORD flags,
                                                             DWORD process);
__declspec(dllimport) BOOL WINAPI Process32First(HANDLE snapshot,
                                                 LPPROCESSENTRY32 entry);
__declspec(dllimport) BOOL WINAPI Process32Next(HANDLE snapshot,
                                                LPPROCESSENTRY32 entry);
#ifdef __cplusplus
}
#endif
#endif
