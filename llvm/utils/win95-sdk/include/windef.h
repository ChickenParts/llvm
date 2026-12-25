// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINDEF_H
#define __WIN95_SDK_WINDEF_H

/* Fundamental types for the 32-bit Windows 95 ABI. */
typedef unsigned char BYTE;
typedef short SHORT;
typedef unsigned short WORD;
typedef unsigned int UINT;
typedef int INT;
typedef int BOOL;
typedef long LONG;
typedef unsigned long DWORD;
typedef unsigned long ULONG;
typedef unsigned long long ULONGLONG;
typedef long long LONGLONG;
typedef unsigned char UCHAR;
typedef unsigned short USHORT;
typedef unsigned long LCID;
typedef unsigned char BOOLEAN;
typedef char CCHAR;
typedef unsigned long ACCESS_MASK;
typedef unsigned long long DWORDLONG;
#ifdef __cplusplus
typedef wchar_t WCHAR;
#else
typedef unsigned short WCHAR;
#endif
typedef char CHAR;
typedef void VOID;

typedef unsigned int UINT_PTR;
typedef int INT_PTR;
typedef unsigned long ULONG_PTR;
typedef long LONG_PTR;
typedef unsigned long DWORD_PTR;
typedef unsigned int SIZE_T;

typedef UINT_PTR WPARAM;
typedef LONG_PTR LPARAM;
typedef LONG_PTR LRESULT;

typedef void *PVOID;
typedef const void *LPCVOID;
typedef void *LPVOID;
typedef BYTE *LPBYTE;
typedef WORD *LPWORD;
typedef DWORD *LPDWORD;
typedef INT *LPINT;
typedef LONG *PLONG;
typedef ULONG *PULONG;
typedef BOOL *PBOOL;
typedef ULONG_PTR *PULONG_PTR;
typedef DWORD *PDWORD;
typedef CHAR *LPSTR;
typedef CHAR *PSTR;
typedef LONG HRESULT;
#ifndef __WIN95_SDK_GUID_DEFINED
#define __WIN95_SDK_GUID_DEFINED
typedef struct _GUID { ULONG Data1; USHORT Data2, Data3; UCHAR Data4[8]; } GUID;
typedef GUID CLSID;
#endif
#define UNALIGNED
#define FAILED(hr) ((HRESULT)(hr) < 0)
typedef const CHAR *LPCSTR;
typedef WCHAR *LPWSTR;
typedef WCHAR *PWSTR;
typedef CHAR *PCHAR;
typedef WCHAR *PWCHAR;
typedef BYTE *PBYTE;
typedef USHORT *PUSHORT;
typedef UCHAR *PUCHAR;
typedef BOOL *LPBOOL;
typedef const WCHAR *LPCWSTR;
typedef const WCHAR *PCWSTR;

typedef PVOID HANDLE;
typedef HANDLE *PHANDLE;
typedef HANDLE *LPHANDLE;
typedef HANDLE HWND;
typedef HANDLE HWINEVENTHOOK;
typedef HANDLE HINSTANCE;
typedef HANDLE HMODULE;
typedef HANDLE HICON;
typedef HANDLE HCURSOR;
typedef HANDLE HBRUSH;
typedef HANDLE HMENU;
typedef WORD ATOM;

#define NTAPI WINAPI
#define DUMMYUNIONNAME
#define DUMMYSTRUCTNAME
#define FAR
#define PASCAL WINAPI
#define WINAPI __attribute__((stdcall))
#define CALLBACK WINAPI
#define APIENTRY WINAPI
#define WINAPIV __attribute__((cdecl))

#ifndef TRUE
#define TRUE 1
#endif
#ifndef FALSE
#define FALSE 0
#endif

#define INVALID_HANDLE_VALUE ((HANDLE)(LONG_PTR)-1)

typedef struct tagPOINT {
  LONG x;
  LONG y;
} POINT, *LPPOINT;

typedef struct tagRECT {
  LONG left;
  LONG top;
  LONG right;
  LONG bottom;
} RECT, *LPRECT;

#endif /* __WIN95_SDK_WINDEF_H */
