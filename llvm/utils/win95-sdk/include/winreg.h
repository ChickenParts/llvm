// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_WINREG_H
#define __WIN95_SDK_WINREG_H
#include <winbase.h>
typedef HANDLE HKEY, *PHKEY;
typedef ACCESS_MASK REGSAM;
typedef LONG LSTATUS;
#define REG_QWORD 11UL
#define HKEY_CLASSES_ROOT ((HKEY)(ULONG_PTR)0x80000000UL)
#define HKEY_CURRENT_USER ((HKEY)(ULONG_PTR)0x80000001UL)
#define HKEY_LOCAL_MACHINE ((HKEY)(ULONG_PTR)0x80000002UL)
#define HKEY_USERS ((HKEY)(ULONG_PTR)0x80000003UL)
#define HKEY_CURRENT_CONFIG ((HKEY)(ULONG_PTR)0x80000005UL)
#define KEY_QUERY_VALUE 1UL
#define KEY_SET_VALUE 2UL
#define KEY_CREATE_SUB_KEY 4UL
#define KEY_ENUMERATE_SUB_KEYS 8UL
#define KEY_NOTIFY 16UL
#define KEY_READ 0x20019UL
#define KEY_WRITE 0x20006UL
#define KEY_ALL_ACCESS 0xF003FUL
#define KEY_WOW64_64KEY 0x0100UL
#define KEY_WOW64_32KEY 0x0200UL
#define REG_NONE 0UL
#define REG_SZ 1UL
#define REG_EXPAND_SZ 2UL
#define REG_BINARY 3UL
#define REG_DWORD 4UL
#define REG_MULTI_SZ 7UL
#define REG_OPTION_NON_VOLATILE 0UL
#ifdef __cplusplus
extern "C" {
#endif
__declspec(dllimport) LONG WINAPI RegOpenKeyExA(HKEY key, LPCSTR subkey,
                                                DWORD options, REGSAM access,
                                                PHKEY result);
__declspec(dllimport) LONG WINAPI RegCloseKey(HKEY key);
__declspec(dllimport) LONG WINAPI RegQueryValueExA(HKEY key, LPCSTR name,
                                                   LPDWORD reserved,
                                                   LPDWORD type, LPBYTE data,
                                                   LPDWORD size);
__declspec(dllimport) LONG WINAPI RegEnumKeyExA(
    HKEY key, DWORD index, LPSTR name, LPDWORD length, LPDWORD reserved,
    LPSTR class_name, LPDWORD class_length, LPFILETIME last_write);
__declspec(dllimport) LONG WINAPI
RegCreateKeyExA(HKEY key, LPCSTR subkey, DWORD reserved, LPSTR class_name,
                DWORD options, REGSAM access, LPSECURITY_ATTRIBUTES security,
                PHKEY result, LPDWORD disposition);
__declspec(dllimport) LONG WINAPI RegSetValueExA(HKEY key, LPCSTR name,
                                                 DWORD reserved, DWORD type,
                                                 const BYTE *data, DWORD size);
__declspec(dllimport) LONG WINAPI RegDeleteValueA(HKEY key, LPCSTR name);
__declspec(dllimport) LONG WINAPI RegDeleteKeyA(HKEY key, LPCSTR subkey);
__declspec(dllimport) BOOL WINAPI GetUserNameA(LPSTR buffer, LPDWORD length);
__declspec(dllimport) LONG WINAPI RegEnumValueA(HKEY key, DWORD index,
                                                LPSTR name, LPDWORD length,
                                                LPDWORD reserved, LPDWORD type,
                                                LPBYTE data, LPDWORD data_size);
__declspec(dllimport) LONG WINAPI RegQueryInfoKeyA(
    HKEY key, LPSTR class_name, LPDWORD class_length, LPDWORD reserved,
    LPDWORD subkeys, LPDWORD max_subkey, LPDWORD max_class, LPDWORD values,
    LPDWORD max_value_name, LPDWORD max_value_data, LPDWORD security_size,
    LPFILETIME last_write);
#ifdef __cplusplus
}
#endif
#endif
