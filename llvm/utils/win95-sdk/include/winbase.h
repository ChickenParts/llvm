// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINBASE_H
#define __WIN95_SDK_WINBASE_H

#include <stdarg.h>
#include <windef.h>

#define MAX_PATH 260

#define STARTF_USESTDHANDLES 0x00000100UL
#define GENERIC_READ 0x80000000UL
#define GENERIC_WRITE 0x40000000UL
#define FILE_SHARE_READ 1UL
#define FILE_SHARE_WRITE 2UL
#define FILE_SHARE_DELETE 4UL
#define CREATE_NEW 1UL
#define CREATE_ALWAYS 2UL
#define OPEN_EXISTING 3UL
#define OPEN_ALWAYS 4UL
#define TRUNCATE_EXISTING 5UL
#define FILE_FLAG_SEQUENTIAL_SCAN 0x08000000UL
#define LANG_ENGLISH 0x09
#define SUBLANG_DEFAULT 0x01
#define MAKELANGID(primary, sub) ((WORD)(((WORD)(sub) << 10) | (WORD)(primary)))
#define CP_UTF8 65001
#define FILE_ATTRIBUTE_READONLY 1UL
#define FILE_ATTRIBUTE_DIRECTORY 0x10UL
#define FILE_ATTRIBUTE_NORMAL 0x80UL
#define INVALID_FILE_ATTRIBUTES 0xffffffffUL
#define INVALID_FILE_SIZE 0xffffffffUL
#define DUPLICATE_CLOSE_SOURCE 1UL
#define DUPLICATE_SAME_ACCESS 2UL
#define HANDLE_FLAG_INHERIT 1UL
#define CREATE_NEW_PROCESS_GROUP 0x00000200UL
#define SYNCHRONIZE 0x00100000UL
#define SEMAPHORE_MODIFY_STATE 2UL
#define STD_INPUT_HANDLE ((DWORD) - 10)
#define STD_OUTPUT_HANDLE ((DWORD) - 11)
#define STD_ERROR_HANDLE ((DWORD) - 12)
#define CTRL_C_EVENT 0UL
#define CTRL_BREAK_EVENT 1UL
#define CONTROL_C_EXIT 0xc000013aUL
#define MAXIMUM_WAIT_OBJECTS 64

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

typedef struct _WIN32_FIND_DATAA {
  DWORD dwFileAttributes;
  FILETIME ftCreationTime, ftLastAccessTime, ftLastWriteTime;
  DWORD nFileSizeHigh, nFileSizeLow, dwReserved0, dwReserved1;
  CHAR cFileName[MAX_PATH];
  CHAR cAlternateFileName[14];
} WIN32_FIND_DATAA, *LPWIN32_FIND_DATAA;

typedef struct _OVERLAPPED {
  ULONG_PTR Internal, InternalHigh;
  union {
    struct {
      DWORD Offset, OffsetHigh;
    };
    PVOID Pointer;
  };
  HANDLE hEvent;
} OVERLAPPED, *LPOVERLAPPED;

typedef struct _COORD {
  SHORT X, Y;
} COORD;
typedef struct _SMALL_RECT {
  SHORT Left, Top, Right, Bottom;
} SMALL_RECT;
typedef struct _CONSOLE_SCREEN_BUFFER_INFO {
  COORD dwSize, dwCursorPosition;
  WORD wAttributes;
  SMALL_RECT srWindow;
  COORD dwMaximumWindowSize;
} CONSOLE_SCREEN_BUFFER_INFO, *PCONSOLE_SCREEN_BUFFER_INFO;
typedef struct _CHAR_INFO {
  union {
    WCHAR UnicodeChar;
    CHAR AsciiChar;
  } Char;
  WORD Attributes;
} CHAR_INFO, *PCHAR_INFO;
typedef struct _EXCEPTION_RECORD EXCEPTION_RECORD;
typedef struct _CONTEXT CONTEXT;
typedef struct _EXCEPTION_POINTERS {
  EXCEPTION_RECORD *ExceptionRecord;
  CONTEXT *ContextRecord;
} EXCEPTION_POINTERS;
typedef BOOL(WINAPI *PHANDLER_ROUTINE)(DWORD);
typedef STARTUPINFOA STARTUPINFO;

typedef union _LARGE_INTEGER {
  struct {
    DWORD LowPart;
    LONG HighPart;
  };
  long long QuadPart;
} LARGE_INTEGER;

typedef struct _SYSTEM_INFO {
  union {
    DWORD dwOemId;
    struct {
      WORD wProcessorArchitecture;
      WORD wReserved;
    };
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

typedef INT_PTR(WINAPI *FARPROC)(void);
typedef DWORD(WINAPI *LPTHREAD_START_ROUTINE)(LPVOID);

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

__declspec(dllimport) HANDLE WINAPI
CreateEventA(LPSECURITY_ATTRIBUTES lpEventAttributes, BOOL bManualReset,
             BOOL bInitialState, LPCSTR lpName);
__declspec(dllimport) BOOL WINAPI SetEvent(HANDLE hEvent);
__declspec(dllimport) DWORD WINAPI WaitForSingleObject(HANDLE hHandle,
                                                       DWORD dwMilliseconds);
__declspec(dllimport) BOOL WINAPI CloseHandle(HANDLE hObject);
__declspec(dllimport) HANDLE WINAPI
CreateMutexA(LPSECURITY_ATTRIBUTES attributes, BOOL initialOwner, LPCSTR name);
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
__declspec(dllimport) BOOL WINAPI
QueryPerformanceFrequency(LARGE_INTEGER *frequency);
__declspec(dllimport) BOOL WINAPI
QueryPerformanceCounter(LARGE_INTEGER *counter);
__declspec(dllimport) DWORD WINAPI GetTickCount(void);
__declspec(dllimport) DWORD WINAPI FormatMessageA(DWORD flags, LPCVOID source,
                                                  DWORD messageId,
                                                  DWORD languageId,
                                                  LPSTR buffer, DWORD size,
                                                  va_list *arguments);
__declspec(dllimport) HANDLE WINAPI LocalFree(HANDLE memory);
__declspec(dllimport) BOOL WINAPI AreFileApisANSI(void);
__declspec(dllimport) int WINAPI MultiByteToWideChar(UINT codePage, DWORD flags,
                                                     LPCSTR source,
                                                     int sourceLength,
                                                     LPWSTR destination,
                                                     int destinationLength);
__declspec(dllimport) int WINAPI
WideCharToMultiByte(UINT codePage, DWORD flags, LPCWSTR source,
                    int sourceLength, LPSTR destination, int destinationLength,
                    LPCSTR defaultCharacter, BOOL *usedDefault);
__declspec(dllimport) HANDLE WINAPI CreateFileA(LPCSTR name, DWORD access,
                                                DWORD share,
                                                LPSECURITY_ATTRIBUTES security,
                                                DWORD disposition, DWORD flags,
                                                HANDLE templateFile);
__declspec(dllimport) BOOL WINAPI ReadFile(HANDLE file, LPVOID data,
                                           DWORD count, LPDWORD read,
                                           LPOVERLAPPED overlapped);
__declspec(dllimport) BOOL WINAPI WriteFile(HANDLE file, LPCVOID data,
                                            DWORD count, LPDWORD written,
                                            LPOVERLAPPED overlapped);
__declspec(dllimport) DWORD WINAPI GetFileSize(HANDLE file, LPDWORD high);
__declspec(dllimport) BOOL WINAPI SetFileAttributesA(LPCSTR path,
                                                     DWORD attributes);
__declspec(dllimport) DWORD WINAPI GetFileAttributesA(LPCSTR path);
__declspec(dllimport) DWORD WINAPI GetFullPathNameA(LPCSTR path, DWORD size,
                                                    LPSTR buffer,
                                                    LPSTR *filePart);
__declspec(dllimport) HANDLE WINAPI FindFirstFileA(LPCSTR pattern,
                                                   LPWIN32_FIND_DATAA data);
__declspec(dllimport) BOOL WINAPI FindNextFileA(HANDLE find,
                                                LPWIN32_FIND_DATAA data);
__declspec(dllimport) BOOL WINAPI FindClose(HANDLE find);
__declspec(dllimport) BOOL WINAPI
CreateDirectoryA(LPCSTR path, LPSECURITY_ATTRIBUTES security);
__declspec(dllimport) BOOL WINAPI RemoveDirectoryA(LPCSTR path);
__declspec(dllimport) BOOL WINAPI DeleteFileA(LPCSTR path);
__declspec(dllimport) BOOL WINAPI MoveFileA(LPCSTR source, LPCSTR destination);
__declspec(dllimport) DWORD WINAPI GetCurrentDirectoryA(DWORD size,
                                                        LPSTR buffer);
__declspec(dllimport) BOOL WINAPI SetCurrentDirectoryA(LPCSTR path);
__declspec(dllimport) HANDLE WINAPI GetCurrentProcess(void);
__declspec(dllimport) DWORD WINAPI GetCurrentProcessId(void);
__declspec(dllimport) BOOL WINAPI DuplicateHandle(HANDLE sourceProcess,
                                                  HANDLE source,
                                                  HANDLE targetProcess,
                                                  HANDLE *target, DWORD access,
                                                  BOOL inherit, DWORD options);
__declspec(dllimport) BOOL WINAPI SetHandleInformation(HANDLE handle,
                                                       DWORD mask, DWORD flags);
__declspec(dllimport) BOOL WINAPI CreatePipe(HANDLE *read, HANDLE *write,
                                             LPSECURITY_ATTRIBUTES attributes,
                                             DWORD size);
__declspec(dllimport) BOOL WINAPI PeekNamedPipe(HANDLE pipe, LPVOID buffer,
                                                DWORD size, LPDWORD read,
                                                LPDWORD available,
                                                LPDWORD left);
__declspec(dllimport) HANDLE WINAPI CreateSemaphoreA(
    LPSECURITY_ATTRIBUTES attributes, LONG initial, LONG maximum, LPCSTR name);
__declspec(dllimport) HANDLE WINAPI OpenSemaphoreA(DWORD access, BOOL inherit,
                                                   LPCSTR name);
__declspec(dllimport) BOOL WINAPI ReleaseSemaphore(HANDLE semaphore,
                                                   LONG release,
                                                   LONG *previous);
__declspec(dllimport) DWORD WINAPI WaitForMultipleObjects(DWORD count,
                                                          const HANDLE *handles,
                                                          BOOL all,
                                                          DWORD milliseconds);
__declspec(dllimport) BOOL WINAPI TerminateProcess(HANDLE process, UINT code);
__declspec(dllimport) HANDLE WINAPI GetStdHandle(DWORD which);
__declspec(dllimport) BOOL WINAPI SetConsoleMode(HANDLE console, DWORD mode);
__declspec(dllimport) BOOL WINAPI
GetConsoleScreenBufferInfo(HANDLE console, PCONSOLE_SCREEN_BUFFER_INFO info);
__declspec(dllimport) BOOL WINAPI SetConsoleCursorPosition(HANDLE console,
                                                           COORD position);
__declspec(dllimport) BOOL WINAPI FillConsoleOutputCharacterA(HANDLE console,
                                                              CHAR character,
                                                              DWORD length,
                                                              COORD position,
                                                              LPDWORD written);
__declspec(dllimport) BOOL WINAPI WriteConsoleOutputA(HANDLE console,
                                                      const CHAR_INFO *buffer,
                                                      COORD size, COORD origin,
                                                      SMALL_RECT *region);
__declspec(dllimport) BOOL WINAPI
SetConsoleCtrlHandler(PHANDLER_ROUTINE handler, BOOL add);
__declspec(dllimport) BOOL WINAPI GenerateConsoleCtrlEvent(DWORD event,
                                                           DWORD group);
__declspec(dllimport) UINT WINAPI GetACP(void);
__declspec(dllimport) UINT WINAPI GetOEMCP(void);
__declspec(dllimport) UINT WINAPI GetConsoleOutputCP(void);

__declspec(dllimport) BOOL WINAPI GetConsoleMode(HANDLE handle, LPDWORD mode);
__declspec(dllimport) BOOL WINAPI WriteConsoleW(HANDLE handle, LPCVOID buffer,
                                                DWORD count, LPDWORD written,
                                                LPVOID reserved);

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
