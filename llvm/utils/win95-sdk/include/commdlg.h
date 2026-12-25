// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* commdlg.h — Common Dialog API definitions
 *
 * Shared header for Chicago Win32 applications.
 * Provides COMDLG32.DLL types, constants, and function prototypes.
 */

#ifndef _COMMDLG_H
#define _COMMDLG_H

#include <windef.h>
#ifdef __cplusplus
extern "C" {
#endif
#include <commctrl.h>

/* =====================================================================
 * OPENFILENAME
 * ===================================================================== */

#define OFN_READONLY             0x00000001
#define OFN_OVERWRITEPROMPT      0x00000002
#define OFN_HIDEREADONLY         0x00000004
#define OFN_NOCHANGEDIR          0x00000008
#define OFN_SHOWHELP             0x00000010
#define OFN_NOVALIDATE           0x00000100
#define OFN_ALLOWMULTISELECT     0x00000200
#define OFN_EXTENSIONDIFFERENT   0x00000400
#define OFN_PATHMUSTEXIST        0x00000800
#define OFN_FILEMUSTEXIST        0x00001000
#define OFN_CREATEPROMPT         0x00002000
#define OFN_SHAREAWARE           0x00004000
#define OFN_NOREADONLYRETURN     0x00008000
#define OFN_NOTESTFILECREATE     0x00010000
#define OFN_ENABLEHOOK           0x00000020
#define OFN_ENABLETEMPLATE       0x00000040
#define OFN_ENABLETEMPLATEHANDLE 0x00000080
#define OFN_EXPLORER             0x00080000

/* Messages the application sends to an Explorer-style dialog (the hook's parent) and notifications it receives in its hook as
 * WM_NOTIFY (CDN_*, lParam an OFNOTIFYA).  Numbers as in the Win95 SDK; behaviour measured with tools/oracle/probes/ofnhook.c. */
#define CDM_FIRST                (WM_USER + 100)
#define CDM_GETSPEC              (CDM_FIRST + 0)
#define CDM_GETFILEPATH          (CDM_FIRST + 1)
#define CDM_GETFOLDERPATH        (CDM_FIRST + 2)
#define CDM_SETCONTROLTEXT       (CDM_FIRST + 4)
#define CDM_HIDECONTROL          (CDM_FIRST + 5)
#define CDM_SETDEFEXT            (CDM_FIRST + 6)
#define CDN_FIRST                ((UINT)-601)
#define CDN_INITDONE             (CDN_FIRST - 0)
#define CDN_SELCHANGE            (CDN_FIRST - 1)
#define CDN_FOLDERCHANGE         (CDN_FIRST - 2)
#define CDN_FILEOK               (CDN_FIRST - 5)

typedef struct {
    DWORD       lStructSize;
    HWND        hwndOwner;
    HINSTANCE   hInstance;
    LPCSTR      lpstrFilter;
    LPSTR       lpstrCustomFilter;
    DWORD       nMaxCustFilter;
    DWORD       nFilterIndex;
    LPSTR       lpstrFile;
    DWORD       nMaxFile;
    LPSTR       lpstrFileTitle;
    DWORD       nMaxFileTitle;
    LPCSTR      lpstrInitialDir;
    LPCSTR      lpstrTitle;
    DWORD       Flags;
    WORD        nFileOffset;
    WORD        nFileExtension;
    LPCSTR      lpstrDefExt;
    LONG        lCustData;
    void       *lpfnHook;
    LPCSTR      lpTemplateName;
} OPENFILENAMEA;

/* =====================================================================
 * CHOOSECOLOR
 * ===================================================================== */

#define CC_RGBINIT              0x00000001
#define CC_FULLOPEN             0x00000002
#define CC_PREVENTFULLOPEN      0x00000004
#define CC_SHOWHELP             0x00000008
#define CC_ANYCOLOR             0x00000100

typedef struct {
    DWORD       lStructSize;
    HWND        hwndOwner;
    HWND        hInstance;
    COLORREF    rgbResult;
    COLORREF   *lpCustColors;
    DWORD       Flags;
    LONG        lCustData;
    void       *lpfnHook;
    LPCSTR      lpTemplateName;
} CHOOSECOLORA;

/* =====================================================================
 * CHOOSEFONT
 * ===================================================================== */

/* Need LOGFONTA from wingdi.h */
#include <wingdi.h>

#define CF_SCREENFONTS          0x00000001
#define CF_PRINTERFONTS         0x00000002
#define CF_BOTH                 (CF_SCREENFONTS | CF_PRINTERFONTS)
#define CF_SHOWHELP             0x00000004
#define CF_INITTOLOGFONTSTRUCT  0x00000040
#define CF_USESTYLE             0x00000080
#define CF_EFFECTS              0x00000100
#define CF_APPLY                0x00000200
#define CF_ANSIONLY             0x00000400
#define CF_FIXEDPITCHONLY       0x00004000
#define CF_FORCEFONTEXIST       0x00010000
#define CF_LIMITSIZE            0x00002000

typedef struct {
    DWORD       lStructSize;
    HWND        hwndOwner;
    HDC         hDC;
    LOGFONTA   *lpLogFont;
    INT         iPointSize;
    DWORD       Flags;
    COLORREF    rgbColors;
    LONG        lCustData;
    void       *lpfnHook;
    LPCSTR      lpTemplateName;
    HINSTANCE   hInstance;
    LPSTR       lpszStyle;
    WORD        nFontType;
    WORD        ___MISSING_ALIGNMENT__;
    INT         nSizeMin;
    INT         nSizeMax;
} CHOOSEFONTA;

typedef struct {
    NMHDR        hdr;
    OPENFILENAMEA *lpOFN;
    LPSTR        pszFile;
} OFNOTIFYA;

/* Function declarations */
BOOL    WINAPI GetOpenFileNameA(OPENFILENAMEA *lpofn);
BOOL    WINAPI GetSaveFileNameA(OPENFILENAMEA *lpofn);
BOOL    WINAPI ChooseColorA(CHOOSECOLORA *lpcc);
BOOL    WINAPI ChooseFontA(CHOOSEFONTA *lpcf);
DWORD   WINAPI CommDlgExtendedError(void);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* _COMMDLG_H */
