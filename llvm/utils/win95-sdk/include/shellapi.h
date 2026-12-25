// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* shellapi.h — Windows Shell API definitions
 *
 * Shared header for Chicago Win32 applications.
 * Provides SHELL32.DLL types, constants, and function prototypes.
 */

#ifndef _SHELLAPI_H
#define _SHELLAPI_H

#include <windef.h>
#ifdef __cplusplus
extern "C" {
#endif

/* ITEMIDLIST — Shell's item identifier list.
 *
 * This is the canonical definition; api/shell32/pidl/pidl.h (SHELL32-internal)
 * declares the identical guarded block so whichever header a translation
 * unit reaches first wins and the other is a no-op.  Two anonymous structs
 * with the same members are still DISTINCT types in C11, so an unguarded
 * duplicate here was a hard redefinition error waiting for any .c that
 * included both this header (or shell32.h) and pidl.h — see pidl.h's own
 * comment for the incident this guard prevents. */
#ifndef _ITEMIDLIST_DEFINED
#define _ITEMIDLIST_DEFINED
#pragma pack(push, 1)
typedef struct _SHITEMID { WORD cb; BYTE abID[1]; } SHITEMID;
typedef struct _ITEMIDLIST { SHITEMID mkid; } ITEMIDLIST;
#pragma pack(pop)
typedef ITEMIDLIST       *LPITEMIDLIST;
typedef const ITEMIDLIST *LPCITEMIDLIST;
#endif

/* IMalloc interface (minimal) */
typedef struct IMalloc IMalloc;

/* BROWSEINFOA */
typedef struct {
    HWND      hwndOwner;
    LPCITEMIDLIST pidlRoot;
    LPSTR     pszDisplayName;
    LPCSTR    lpszTitle;
    UINT      ulFlags;
    int (CALLBACK *lpfn)(HWND, UINT, LPARAM, LPARAM);
    LPARAM    lParam;
    int       iImage;
} BROWSEINFOA;

/* SHFILEOPERATIONA (Win95 layout is packed: 30 bytes) */
#pragma pack(push, 1)
typedef struct {
    HWND    hwnd;
    UINT    wFunc;
    LPCSTR  pFrom;
    LPCSTR  pTo;
    WORD    fFlags;
    BOOL    fAnyOperationsAborted;
    LPVOID  hNameMappings;
    LPCSTR  lpszProgressTitle;
} SHFILEOPSTRUCTA;
#pragma pack(pop)

/* NOTIFYICONDATAA */
#define NIF_MESSAGE 0x01
#define NIF_ICON    0x02
#define NIF_TIP     0x04

#define NIM_ADD    0
#define NIM_MODIFY 1
#define NIM_DELETE 2

typedef struct {
    DWORD  cbSize;
    HWND   hWnd;
    UINT   uID;
    UINT   uFlags;
    UINT   uCallbackMessage;
    HANDLE hIcon;
    char   szTip[64];
} NOTIFYICONDATAA;

/* DROPFILES structure — header for drag-and-drop / clipboard file lists.
 * pFiles = byte offset from start of struct to the double-null terminated
 * file list.  fWide = FALSE for ANSI. */
typedef struct {
    DWORD pFiles;   /* offset to file list */
    POINT pt;       /* drop point (client coords) */
    BOOL  fNC;      /* TRUE if in non-client area */
    BOOL  fWide;    /* TRUE if Unicode file list */
} DROPFILES;

/* Drop effect values for "Preferred DropEffect" clipboard format */
#define DROPEFFECT_NONE   0
#define DROPEFFECT_COPY   1
#define DROPEFFECT_MOVE   2
#define DROPEFFECT_LINK   4

/* CSIDL constants */
#define CSIDL_DESKTOP     0x0000
#define CSIDL_PROGRAMS    0x0002
#define CSIDL_PERSONAL    0x0005
#define CSIDL_APPDATA     0x001A
#define CSIDL_WINDOWS     0x0024
#define CSIDL_SYSTEM      0x0025

/* Function declarations */
HINSTANCE WINAPI ShellExecuteA(HWND hwnd, LPCSTR lpOperation, LPCSTR lpFile,
                                LPCSTR lpParameters, LPCSTR lpDirectory, int nShowCmd);
BOOL      WINAPI SHGetPathFromIDListA(LPCITEMIDLIST pidl, LPSTR pszPath);
BOOL      WINAPI SHGetSpecialFolderPathA(HWND hwndOwner, LPSTR lpszPath, int nFolder, BOOL fCreate);
BOOL      WINAPI Shell_NotifyIconA(DWORD dwMessage, NOTIFYICONDATAA *lpData);
LPITEMIDLIST WINAPI SHBrowseForFolderA(BROWSEINFOA *lpbi);
HRESULT   WINAPI SHGetMalloc(IMalloc **ppMalloc);
int       WINAPI SHFileOperationA(SHFILEOPSTRUCTA *lpFileOp);

#ifndef FO_MOVE
#define FO_MOVE               0x0001
#define FO_COPY               0x0002
#define FO_DELETE             0x0003
#define FO_RENAME             0x0004
#endif
#ifndef FOF_MULTIDESTFILES
#define FOF_MULTIDESTFILES    0x0001
#define FOF_CONFIRMMOUSE      0x0002
#define FOF_SILENT            0x0004
#define FOF_RENAMEONCOLLISION 0x0008
#define FOF_NOCONFIRMATION    0x0010
#define FOF_WANTMAPPINGHANDLE 0x0020
#define FOF_ALLOWUNDO         0x0040
#define FOF_FILESONLY         0x0080
#define FOF_SIMPLEPROGRESS    0x0100
#define FOF_NOCONFIRMMKDIR    0x0200
#define FOF_NOERRORUI         0x0400
#endif

/* SHGetFileInfo (the same definitions as SHELL32's own sh_types.h, guarded alike) */
#ifndef _SHFILEINFOA_DEFINED
#define _SHFILEINFOA_DEFINED
typedef struct _SHFILEINFOA {
    HICON hIcon;
    int   iIcon;
    DWORD dwAttributes;
    CHAR  szDisplayName[260];
    CHAR  szTypeName[80];
} SHFILEINFOA;
#endif
#ifndef SHGFI_ICON
#define SHGFI_ICON            0x000000100
#define SHGFI_DISPLAYNAME     0x000000200
#define SHGFI_TYPENAME        0x000000400
#define SHGFI_ATTRIBUTES      0x000000800
#define SHGFI_ICONLOCATION    0x000001000
#define SHGFI_EXETYPE         0x000002000
#define SHGFI_SYSICONINDEX    0x000004000
#define SHGFI_LINKOVERLAY     0x000008000
#define SHGFI_SELECTED        0x000010000
#define SHGFI_LARGEICON       0x000000000
#define SHGFI_SMALLICON       0x000000001
#define SHGFI_OPENICON        0x000000002
#define SHGFI_SHELLICONSIZE   0x000000004
#define SHGFI_PIDL            0x000000008
#define SHGFI_USEFILEATTRIBUTES 0x000000010
#endif
DWORD WINAPI SHGetFileInfoA(LPCSTR pszPath, DWORD dwFileAttributes, LPVOID psfi, UINT cbFileInfo, UINT uFlags);

/* Drag-and-drop APIs */
void WINAPI DragAcceptFiles(HWND hWnd, BOOL fAccept);
void WINAPI DragFinish(HANDLE hDrop);
UINT WINAPI DragQueryFileA(HANDLE hDrop, UINT iFile, LPSTR lpszFile, UINT cch);
HICON WINAPI ExtractIconA(HINSTANCE hInst, LPCSTR lpszExeFileName, UINT nIconIndex);
int WINAPI ShellAboutA(HWND hWnd, LPCSTR szApp, LPCSTR szOtherStuff, HICON hIcon);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* _SHELLAPI_H */
