// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINUSER_H
#define __WIN95_SDK_WINUSER_H

#include <windef.h>
#include <stdarg.h>

#define WM_CREATE 0x0001U
#define WM_DESTROY 0x0002U
#define WM_QUIT 0x0012U
#define WM_APP 0x8000U

#define WS_OVERLAPPED 0x00000000UL
#define WS_CAPTION 0x00C00000UL
#define WS_SYSMENU 0x00080000UL
#define WS_THICKFRAME 0x00040000UL
#define WS_MINIMIZEBOX 0x00020000UL
#define WS_MAXIMIZEBOX 0x00010000UL
#define WS_OVERLAPPEDWINDOW \
  (WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_THICKFRAME | WS_MINIMIZEBOX | \
   WS_MAXIMIZEBOX)

#define SW_HIDE 0
#define SW_SHOWMINNOACTIVE 7
#define SW_SHOWDEFAULT 10
#define CW_USEDEFAULT ((INT)0x80000000UL)
#define MB_OK 0x00000000UL
#define MB_ICONEXCLAMATION 0x00000030UL

#pragma pack(push, 4)

typedef LRESULT (CALLBACK *WNDPROC)(HWND hWnd, UINT message, WPARAM wParam,
                                    LPARAM lParam);
typedef INT_PTR (CALLBACK *DLGPROC)(HWND, UINT, WPARAM, LPARAM);

typedef struct tagWNDCLASSA {
  UINT style;
  WNDPROC lpfnWndProc;
  INT cbClsExtra;
  INT cbWndExtra;
  HINSTANCE hInstance;
  HICON hIcon;
  HCURSOR hCursor;
  HBRUSH hbrBackground;
  LPCSTR lpszMenuName;
  LPCSTR lpszClassName;
} WNDCLASSA, *LPWNDCLASSA;

typedef struct tagMSG {
  HWND hwnd;
  UINT message;
  WPARAM wParam;
  LPARAM lParam;
  DWORD time;
  POINT pt;
} MSG, *LPMSG;

typedef struct _ICONINFO {
  BOOL fIcon;
  DWORD xHotspot;
  DWORD yHotspot;
  HBITMAP hbmMask;
  HBITMAP hbmColor;
} ICONINFO, *PICONINFO;

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) INT WINAPI wvsprintfA(LPSTR buffer, LPCSTR format,
                                            va_list arguments);
__declspec(dllimport) INT WINAPIV wsprintfA(LPSTR buffer, LPCSTR format, ...);
__declspec(dllimport) HDC WINAPI GetDC(HWND window);
__declspec(dllimport) INT WINAPI ReleaseDC(HWND window, HDC dc);
__declspec(dllimport) BOOL WINAPI GetWindowRect(HWND window, LPRECT rect);
__declspec(dllimport) BOOL WINAPI GetIconInfo(HICON icon, PICONINFO info);
__declspec(dllimport) BOOL WINAPI DestroyIcon(HICON icon);
__declspec(dllimport) INT WINAPI MessageBoxA(HWND, LPCSTR, LPCSTR, UINT);
__declspec(dllimport) INT WINAPI FillRect(HDC, const RECT *, HBRUSH);
__declspec(dllimport) INT WINAPI FrameRect(HDC, const RECT *, HBRUSH);
__declspec(dllimport) INT WINAPI DrawTextA(HDC, LPCSTR, INT, LPRECT, UINT);

__declspec(dllimport) ATOM WINAPI RegisterClassA(const WNDCLASSA *lpWndClass);
__declspec(dllimport) BOOL WINAPI UnregisterClassA(LPCSTR lpClassName,
                                                    HINSTANCE hInstance);
__declspec(dllimport) HWND WINAPI CreateWindowExA(
    DWORD dwExStyle, LPCSTR lpClassName, LPCSTR lpWindowName, DWORD dwStyle,
    INT x, INT y, INT nWidth, INT nHeight, HWND hWndParent, HMENU hMenu,
    HINSTANCE hInstance, LPVOID lpParam);
__declspec(dllimport) LRESULT WINAPI DefWindowProcA(HWND hWnd, UINT message,
                                                     WPARAM wParam,
                                                     LPARAM lParam);
__declspec(dllimport) BOOL WINAPI PostMessageA(HWND hWnd, UINT message,
                                                WPARAM wParam, LPARAM lParam);
__declspec(dllimport) BOOL WINAPI GetMessageA(LPMSG lpMsg, HWND hWnd,
                                               UINT wMsgFilterMin,
                                               UINT wMsgFilterMax);
__declspec(dllimport) BOOL WINAPI TranslateMessage(const MSG *lpMsg);
__declspec(dllimport) LRESULT WINAPI DispatchMessageA(const MSG *lpMsg);
__declspec(dllimport) BOOL WINAPI DestroyWindow(HWND hWnd);
__declspec(dllimport) VOID WINAPI PostQuitMessage(INT nExitCode);
__declspec(dllimport) BOOL WINAPI ShowWindow(HWND hWnd, INT nCmdShow);

#ifdef __cplusplus
} /* extern "C" */
#endif

#pragma pack(pop)

#endif /* __WIN95_SDK_WINUSER_H */
