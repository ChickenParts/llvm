// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINBASE_H
#define __WIN95_SDK_WINBASE_H

#include <windef.h>
#include <stdarg.h>

#define MAX_PATH 260

#define DLL_PROCESS_DETACH 0
#define DLL_PROCESS_ATTACH 1
#define DLL_THREAD_ATTACH 2
#define DLL_THREAD_DETACH 3

#define STARTF_USESHOWWINDOW 0x00000001UL

#define WAIT_OBJECT_0 0x00000000UL
#define WAIT_ABANDONED 0x00000080UL
#define WAIT_TIMEOUT 0x00000102UL
#define WAIT_FAILED 0xFFFFFFFFUL
#define INFINITE 0xFFFFFFFFUL
#define HEAP_ZERO_MEMORY 0x00000008UL
#define TLS_OUT_OF_INDEXES 0xFFFFFFFFUL
#define FORMAT_MESSAGE_ALLOCATE_BUFFER 0x00000100UL
#define FORMAT_MESSAGE_IGNORE_INSERTS 0x00000200UL
#define FORMAT_MESSAGE_FROM_SYSTEM 0x00001000UL
#define CP_ACP 0
#define CP_OEMCP 1
#define MB_ERR_INVALID_CHARS 0x00000008UL

#pragma pack(push, 4)

typedef struct _SECURITY_ATTRIBUTES {
  DWORD nLength;
  LPVOID lpSecurityDescriptor;
  BOOL bInheritHandle;
} SECURITY_ATTRIBUTES, *LPSECURITY_ATTRIBUTES;

typedef struct _STARTUPINFOA {
  DWORD cb;
  LPSTR lpReserved;
  LPSTR lpDesktop;
  LPSTR lpTitle;
  DWORD dwX;
  DWORD dwY;
  DWORD dwXSize;
  DWORD dwYSize;
  DWORD dwXCountChars;
  DWORD dwYCountChars;
  DWORD dwFillAttribute;
  DWORD dwFlags;
  WORD wShowWindow;
  WORD cbReserved2;
  BYTE *lpReserved2;
  HANDLE hStdInput;
  HANDLE hStdOutput;
  HANDLE hStdError;
} STARTUPINFOA, *LPSTARTUPINFOA;

typedef struct _PROCESS_INFORMATION {
  HANDLE hProcess;
  HANDLE hThread;
  DWORD dwProcessId;
  DWORD dwThreadId;
} PROCESS_INFORMATION, *LPPROCESS_INFORMATION;

typedef struct _FILETIME {
  DWORD dwLowDateTime;
  DWORD dwHighDateTime;
} FILETIME, *LPFILETIME;

typedef union _LARGE_INTEGER {
  struct { DWORD LowPart; LONG HighPart; };
  long long QuadPart;
} LARGE_INTEGER;

typedef struct _SYSTEM_INFO {
  union {
    DWORD dwOemId;
    struct { WORD wProcessorArchitecture; WORD wReserved; };
  };
  DWORD dwPageSize;
  LPVOID lpMinimumApplicationAddress;
  LPVOID lpMaximumApplicationAddress;
  DWORD_PTR dwActiveProcessorMask;
  DWORD dwNumberOfProcessors;
  DWORD dwProcessorType;
  DWORD dwAllocationGranularity;
  WORD wProcessorLevel;
  WORD wProcessorRevision;
} SYSTEM_INFO, *LPSYSTEM_INFO;

typedef INT_PTR (WINAPI *FARPROC)(void);
typedef DWORD (WINAPI *LPTHREAD_START_ROUTINE)(LPVOID);

#ifdef __cplusplus
extern "C" {
#endif

__declspec(dllimport) HMODULE WINAPI GetModuleHandleA(LPCSTR lpModuleName);
__declspec(dllimport) DWORD WINAPI GetModuleFileNameA(HMODULE hModule,
                                                       LPSTR lpFilename,
                                                       DWORD nSize);
__declspec(dllimport) LPSTR WINAPI GetCommandLineA(void);
__declspec(dllimport) VOID WINAPI GetStartupInfoA(LPSTARTUPINFOA lpStartupInfo);
__declspec(dllimport) __declspec(noreturn) VOID WINAPI
ExitProcess(UINT uExitCode);

__declspec(dllimport) HMODULE WINAPI LoadLibraryA(LPCSTR lpLibFileName);
__declspec(dllimport) FARPROC WINAPI GetProcAddress(HMODULE hModule,
                                                     LPCSTR lpProcName);
__declspec(dllimport) BOOL WINAPI FreeLibrary(HMODULE hLibModule);

__declspec(dllimport) HANDLE WINAPI CreateEventA(
    LPSECURITY_ATTRIBUTES lpEventAttributes, BOOL bManualReset,
    BOOL bInitialState, LPCSTR lpName);
__declspec(dllimport) BOOL WINAPI SetEvent(HANDLE hEvent);
__declspec(dllimport) DWORD WINAPI WaitForSingleObject(HANDLE hHandle,
                                                        DWORD dwMilliseconds);
__declspec(dllimport) BOOL WINAPI CloseHandle(HANDLE hObject);
__declspec(dllimport) HANDLE WINAPI CreateMutexA(
    LPSECURITY_ATTRIBUTES attributes, BOOL initialOwner, LPCSTR name);
__declspec(dllimport) BOOL WINAPI ReleaseMutex(HANDLE mutex);
__declspec(dllimport) LONG WINAPI InterlockedExchange(volatile LONG *target,
                                                      LONG value);
__declspec(dllimport) HANDLE WINAPI CreateThread(
    LPSECURITY_ATTRIBUTES attributes, SIZE_T stackSize,
    LPTHREAD_START_ROUTINE start, LPVOID argument, DWORD flags, LPDWORD id);
__declspec(dllimport) BOOL WINAPI GetExitCodeThread(HANDLE thread,
                                                    LPDWORD exitCode);
__declspec(dllimport) DWORD WINAPI GetCurrentThreadId(void);
__declspec(dllimport) VOID WINAPI Sleep(DWORD milliseconds);
__declspec(dllimport) HANDLE WINAPI GetProcessHeap(void);
__declspec(dllimport) LPVOID WINAPI HeapAlloc(HANDLE heap, DWORD flags,
                                             SIZE_T size);
__declspec(dllimport) BOOL WINAPI HeapFree(HANDLE heap, DWORD flags,
                                          LPVOID memory);
__declspec(dllimport) DWORD WINAPI TlsAlloc(void);
__declspec(dllimport) BOOL WINAPI TlsFree(DWORD index);
__declspec(dllimport) LPVOID WINAPI TlsGetValue(DWORD index);
__declspec(dllimport) BOOL WINAPI TlsSetValue(DWORD index, LPVOID value);
__declspec(dllimport) VOID WINAPI SetLastError(DWORD error);
__declspec(dllimport) VOID WINAPI GetSystemInfo(LPSYSTEM_INFO info);
__declspec(dllimport) VOID WINAPI GetSystemTimeAsFileTime(LPFILETIME time);
__declspec(dllimport) BOOL WINAPI QueryPerformanceFrequency(LARGE_INTEGER *frequency);
__declspec(dllimport) BOOL WINAPI QueryPerformanceCounter(LARGE_INTEGER *counter);
__declspec(dllimport) DWORD WINAPI GetTickCount(void);
__declspec(dllimport) DWORD WINAPI FormatMessageA(DWORD flags, LPCVOID source,
    DWORD messageId, DWORD languageId, LPSTR buffer, DWORD size,
    va_list *arguments);
__declspec(dllimport) HANDLE WINAPI LocalFree(HANDLE memory);
__declspec(dllimport) BOOL WINAPI AreFileApisANSI(void);
__declspec(dllimport) int WINAPI MultiByteToWideChar(UINT codePage, DWORD flags,
    LPCSTR source, int sourceLength, LPWSTR destination, int destinationLength);
__declspec(dllimport) int WINAPI WideCharToMultiByte(UINT codePage, DWORD flags,
    LPCWSTR source, int sourceLength, LPSTR destination, int destinationLength,
    LPCSTR defaultCharacter, BOOL *usedDefault);
__declspec(dllimport) BOOL WINAPI GetConsoleMode(HANDLE handle, LPDWORD mode);
__declspec(dllimport) BOOL WINAPI WriteConsoleW(HANDLE handle, LPCVOID buffer,
    DWORD count, LPDWORD written, LPVOID reserved);

__declspec(dllimport) BOOL WINAPI CreateProcessA(
    LPCSTR lpApplicationName, LPSTR lpCommandLine,
    LPSECURITY_ATTRIBUTES lpProcessAttributes,
    LPSECURITY_ATTRIBUTES lpThreadAttributes, BOOL bInheritHandles,
    DWORD dwCreationFlags, LPVOID lpEnvironment, LPCSTR lpCurrentDirectory,
    LPSTARTUPINFOA lpStartupInfo, LPPROCESS_INFORMATION lpProcessInformation);
__declspec(dllimport) BOOL WINAPI GetExitCodeProcess(HANDLE hProcess,
                                                      LPDWORD lpExitCode);
__declspec(dllimport) DWORD WINAPI GetLastError(void);
__declspec(dllimport) VOID WINAPI OutputDebugStringA(LPCSTR lpOutputString);

#ifdef __cplusplus
} /* extern "C" */
#endif

#pragma pack(pop)

#endif /* __WIN95_SDK_WINBASE_H */
