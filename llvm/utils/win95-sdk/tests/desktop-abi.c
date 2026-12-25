// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <windows.h>
#include <commdlg.h>
#include <shellapi.h>
#include <ole2.h>
#include <commctrl.h>
#include <mmsystem.h>
#include <shlobj.h>
#include <stdarg.h>

static_assert(sizeof(GUID) == 16);
static_assert(sizeof(BITMAPINFOHEADER) == 40);
static_assert(sizeof(LOGFONTA) == 60);
static_assert(sizeof(OPENFILENAMEA) == 76);
static_assert(sizeof(WAVEFORMATEX) == 18);

static int format(char *buffer, const char *pattern, ...) {
  va_list arguments;
  va_start(arguments, pattern);
  int result = wvsprintfA(buffer, pattern, arguments);
  va_end(arguments);
  return result + lstrlenA(buffer);
}

int main(int argc, char **argv) {
  LONG counter = 0;
  char buffer[32];
  HDC dc = CreateCompatibleDC(0);
  if (!dc || !DeleteDC(dc))
    return 1;
  OPENFILENAMEA dialog = {0};
  dialog.lStructSize = sizeof(dialog);
  if (argc > 1)
    GetOpenFileNameA(&dialog);
  InitCommonControls();
  if (OleInitialize(0) >= 0)
    OleUninitialize();
  if (argc > 2)
    ShellExecuteA(0, "open", argv[1], 0, 0, SW_SHOWMINNOACTIVE);
  if (format(buffer, "%d", InterlockedIncrement(&counter)) != 2 ||
      buffer[0] != '1' || buffer[1] != '\0')
    return 2;
  if (wsprintfA(buffer, "%s", "SDK") != 3 || lstrlenA(buffer) != 3)
    return 3;
  (void)timeGetTime();
  return 37;
}
