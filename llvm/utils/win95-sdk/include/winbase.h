// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef __WIN95_SDK_WINBASE_H
#define __WIN95_SDK_WINBASE_H

#include <stdarg.h>
#include <windef.h>

#define MAX_PATH 260

#define DELETE 0x00010000UL
#define FILE_ATTRIBUTE_HIDDEN 2UL
#define FILE_ATTRIBUTE_SYSTEM 4UL
#define FILE_ATTRIBUTE_ARCHIVE 0x20UL
#define FILE_ATTRIBUTE_TEMPORARY 0x100UL
#define FILE_ATTRIBUTE_SPARSE_FILE 0x200UL
#define FILE_ATTRIBUTE_REPARSE_POINT 0x400UL
#define FILE_FLAG_DELETE_ON_CLOSE 0x04000000UL
#define FILE_FLAG_BACKUP_SEMANTICS 0x02000000UL
#define FILE_FLAG_OPEN_REPARSE_POINT 0x00200000UL
#define FILE_FLAG_WRITE_THROUGH 0x80000000UL
#define FILE_FLAG_OVERLAPPED 0x40000000UL
#define FILE_BEGIN 0UL
#define FILE_CURRENT 1UL
#define FILE_END 2UL
#define INVALID_SET_FILE_POINTER 0xffffffffUL
#define FILE_TYPE_UNKNOWN 0UL
#define FILE_TYPE_DISK 1UL
#define FILE_TYPE_CHAR 2UL
#define FILE_TYPE_PIPE 3UL
#define PROCESS_QUERY_INFORMATION 0x0400UL
#define MB_PRECOMPOSED 1UL
#define LANG_NEUTRAL 0
#define SUBLANG_NEUTRAL 0
#define LOAD_WITH_ALTERED_SEARCH_PATH 8UL
#define LOAD_LIBRARY_SEARCH_SYSTEM32 0x0800UL
#define VER_PLATFORM_WIN32_WINDOWS 1UL
#define VER_PLATFORM_WIN32_NT 2UL
#define MOVEFILE_REPLACE_EXISTING 1UL
#define MOVEFILE_COPY_ALLOWED 2UL
#define MOVEFILE_WRITE_THROUGH 8UL
#define MAXDWORD 0xffffffffUL
#define MAX_COMPUTERNAME_LENGTH 15
#define STILL_ACTIVE 259UL
#define FILE_READ_ATTRIBUTES 0x0080UL
#define FILE_WRITE_ATTRIBUTES 0x0100UL
#define FILE_ATTRIBUTE_OFFLINE 0x1000UL
#define FILE_ATTRIBUTE_NOT_CONTENT_INDEXED 0x2000UL
#define DRIVE_UNKNOWN 0
#define DRIVE_NO_ROOT_DIR 1
#define DRIVE_REMOVABLE 2
#define DRIVE_FIXED 3
#define DRIVE_REMOTE 4
#define DRIVE_CDROM 5
#define DRIVE_RAMDISK 6
#define MEM_COMMIT 0x1000UL
#define MEM_RESERVE 0x2000UL
#define MEM_RELEASE 0x8000UL
#define PAGE_READWRITE 4UL
#define PAGE_NOACCESS 1UL
#define PAGE_WRITECOPY 8UL
#define PAGE_EXECUTE 0x10UL
#define PAGE_EXECUTE_READ 0x20UL
#define PAGE_EXECUTE_READWRITE 0x40UL
#define MEM_LARGE_PAGES 0x20000000UL
#define LMEM_FIXED 0
#define CREATE_SUSPENDED 4UL
#define CREATE_UNICODE_ENVIRONMENT 0x400UL
#define CREATE_NO_WINDOW 0x08000000UL
#define FILE_FLAG_RANDOM_ACCESS 0x10000000UL
#define PROCESS_TERMINATE 1UL
#define SEM_NOGPFAULTERRORBOX 2UL
#define SEM_FAILCRITICALERRORS 1UL
#define SEM_NOOPENFILEERRORBOX 0x8000UL
#define FORMAT_MESSAGE_MAX_WIDTH_MASK 0xffUL
#define DETACHED_PROCESS 8UL
#define VER_PLATFORM_WIN32s 0UL
#define PAGE_READONLY 2UL
#define FILE_MAP_READ 4UL
#define FILE_MAP_COPY 1UL
#define FILE_MAP_WRITE 2UL
#define LOCALE_USER_DEFAULT 0x0400UL
#define LCMAP_LOWERCASE 0x00000100UL
#define PROCESS_QUERY_INFORMATION 0x0400UL
#define FOREGROUND_BLUE 1
#define FOREGROUND_GREEN 2
#define FOREGROUND_RED 4
#define FOREGROUND_INTENSITY 8
#define BACKGROUND_BLUE 16
#define BACKGROUND_GREEN 32
#define BACKGROUND_RED 64
#define BACKGROUND_INTENSITY 128
#define ENABLE_LINE_INPUT 2UL
#define LOCKFILE_FAIL_IMMEDIATELY 1UL
#define LOCKFILE_EXCLUSIVE_LOCK 2UL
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
} SECURITY_ATTRIBUTES, *LPSECURITY_ATTRIBUTES, *PSECURITY_ATTRIBUTES;

typedef struct _CPINFO {
  UINT MaxCharSize;
  BYTE DefaultChar[2];
  BYTE LeadByte[12];
} CPINFO, *LPCPINFO;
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

typedef struct _WIN32_FIND_DATAW {
  DWORD dwFileAttributes;
  FILETIME ftCreationTime, ftLastAccessTime, ftLastWriteTime;
  DWORD nFileSizeHigh, nFileSizeLow, dwReserved0, dwReserved1;
  WCHAR cFileName[MAX_PATH];
  WCHAR cAlternateFileName[14];
} WIN32_FIND_DATAW, *LPWIN32_FIND_DATAW;

typedef struct _WIN32_FILE_ATTRIBUTE_DATA {
  DWORD dwFileAttributes;
  FILETIME ftCreationTime, ftLastAccessTime, ftLastWriteTime;
  DWORD nFileSizeHigh, nFileSizeLow;
} WIN32_FILE_ATTRIBUTE_DATA, *LPWIN32_FILE_ATTRIBUTE_DATA;

typedef enum _LOGICAL_PROCESSOR_RELATIONSHIP {
  RelationProcessorCore, RelationNumaNode, RelationCache, RelationProcessorPackage,
  RelationGroup = 4, RelationAll = 0xffff
} LOGICAL_PROCESSOR_RELATIONSHIP;
typedef enum _PROCESSOR_CACHE_TYPE { CacheUnified, CacheInstruction, CacheData, CacheTrace } PROCESSOR_CACHE_TYPE;
typedef struct _CACHE_DESCRIPTOR {
  BYTE Level, Associativity;
  WORD LineSize;
  DWORD Size;
  PROCESSOR_CACHE_TYPE Type;
} CACHE_DESCRIPTOR;
typedef struct _SYSTEM_LOGICAL_PROCESSOR_INFORMATION {
  ULONG_PTR ProcessorMask;
  LOGICAL_PROCESSOR_RELATIONSHIP Relationship;
  union {
    struct { BYTE Flags; } ProcessorCore;
    struct { DWORD NodeNumber; } NumaNode;
    CACHE_DESCRIPTOR Cache;
    ULONGLONG Reserved[2];
  };
} SYSTEM_LOGICAL_PROCESSOR_INFORMATION, *PSYSTEM_LOGICAL_PROCESSOR_INFORMATION;

typedef struct _BY_HANDLE_FILE_INFORMATION {
  DWORD dwFileAttributes;
  FILETIME ftCreationTime, ftLastAccessTime, ftLastWriteTime;
  DWORD dwVolumeSerialNumber, nFileSizeHigh, nFileSizeLow;
  DWORD nNumberOfLinks, nFileIndexHigh, nFileIndexLow;
} BY_HANDLE_FILE_INFORMATION, *LPBY_HANDLE_FILE_INFORMATION;

typedef struct _SYSTEMTIME {
  WORD wYear, wMonth, wDayOfWeek, wDay, wHour, wMinute, wSecond, wMilliseconds;
} SYSTEMTIME, *LPSYSTEMTIME;

typedef struct _OSVERSIONINFOA {
  DWORD dwOSVersionInfoSize, dwMajorVersion, dwMinorVersion, dwBuildNumber, dwPlatformId;
  CHAR szCSDVersion[128];
} OSVERSIONINFOA, *LPOSVERSIONINFOA;

typedef struct _OSVERSIONINFOEXA {
  DWORD dwOSVersionInfoSize, dwMajorVersion, dwMinorVersion, dwBuildNumber, dwPlatformId;
  CHAR szCSDVersion[128];
  WORD wServicePackMajor, wServicePackMinor, wSuiteMask;
  BYTE wProductType, wReserved;
} OSVERSIONINFOEXA, *LPOSVERSIONINFOEXA;
typedef struct _OSVERSIONINFOW {
  DWORD dwOSVersionInfoSize, dwMajorVersion, dwMinorVersion, dwBuildNumber, dwPlatformId;
  WCHAR szCSDVersion[128];
} OSVERSIONINFOW, *LPOSVERSIONINFOW;
typedef OSVERSIONINFOW RTL_OSVERSIONINFOW, *PRTL_OSVERSIONINFOW;
typedef struct _MEMORYSTATUS {
  DWORD dwLength, dwMemoryLoad;
  SIZE_T dwTotalPhys, dwAvailPhys, dwTotalPageFile, dwAvailPageFile, dwTotalVirtual, dwAvailVirtual;
} MEMORYSTATUS, *LPMEMORYSTATUS;
typedef struct _MEMORYSTATUSEX {
  DWORD dwLength, dwMemoryLoad;
  DWORDLONG ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile;
  DWORDLONG ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
} MEMORYSTATUSEX, *LPMEMORYSTATUSEX;
typedef struct _FILE_ID_128 { BYTE Identifier[16]; } FILE_ID_128;

typedef struct _STARTUPINFOW {
  DWORD cb;
  LPWSTR lpReserved, lpDesktop, lpTitle;
  DWORD dwX, dwY, dwXSize, dwYSize, dwXCountChars, dwYCountChars;
  DWORD dwFillAttribute, dwFlags;
  WORD wShowWindow, cbReserved2;
  BYTE *lpReserved2;
  HANDLE hStdInput, hStdOutput, hStdError;
} STARTUPINFOW, *LPSTARTUPINFOW;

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
typedef struct _KEY_EVENT_RECORD { BOOL bKeyDown; WORD wRepeatCount, wVirtualKeyCode, wVirtualScanCode; union { WCHAR UnicodeChar; CHAR AsciiChar; } uChar; DWORD dwControlKeyState; } KEY_EVENT_RECORD;
typedef struct _MOUSE_EVENT_RECORD { COORD dwMousePosition; DWORD dwButtonState, dwControlKeyState, dwEventFlags; } MOUSE_EVENT_RECORD;
typedef struct _WINDOW_BUFFER_SIZE_RECORD { COORD dwSize; } WINDOW_BUFFER_SIZE_RECORD;
typedef struct _MENU_EVENT_RECORD { UINT dwCommandId; } MENU_EVENT_RECORD;
typedef struct _FOCUS_EVENT_RECORD { BOOL bSetFocus; } FOCUS_EVENT_RECORD;
typedef struct _INPUT_RECORD { WORD EventType; union { KEY_EVENT_RECORD KeyEvent; MOUSE_EVENT_RECORD MouseEvent; WINDOW_BUFFER_SIZE_RECORD WindowBufferSizeEvent; MENU_EVENT_RECORD MenuEvent; FOCUS_EVENT_RECORD FocusEvent; } Event; } INPUT_RECORD;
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
typedef struct _RTL_CRITICAL_SECTION_DEBUG *PRTL_CRITICAL_SECTION_DEBUG;
typedef struct _RTL_CRITICAL_SECTION {
  PRTL_CRITICAL_SECTION_DEBUG DebugInfo;
  LONG LockCount;
  LONG RecursionCount;
  HANDLE OwningThread;
  HANDLE LockSemaphore;
  ULONG_PTR SpinCount;
} CRITICAL_SECTION, *LPCRITICAL_SECTION;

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

typedef union _ULARGE_INTEGER {
  struct { DWORD LowPart, HighPart; };
  unsigned long long QuadPart;
} ULARGE_INTEGER;

typedef struct _MEMORY_BASIC_INFORMATION {
  PVOID BaseAddress;
  PVOID AllocationBase;
  DWORD AllocationProtect;
  SIZE_T RegionSize;
  DWORD State;
  DWORD Protect;
  DWORD Type;
} MEMORY_BASIC_INFORMATION, *PMEMORY_BASIC_INFORMATION;

typedef PVOID CONDITION_VARIABLE, *PCONDITION_VARIABLE;
#define RTL_CONDITION_VARIABLE_INIT {0}
typedef union _INIT_ONCE { PVOID Ptr; } INIT_ONCE, *PINIT_ONCE;
#define INIT_ONCE_STATIC_INIT {0}
typedef BOOL (WINAPI *PINIT_ONCE_FN)(PINIT_ONCE once, PVOID parameter, PVOID *context);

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

__declspec(dllimport) VOID WINAPI InitializeCriticalSection(LPCRITICAL_SECTION section);
__declspec(dllimport) VOID WINAPI DeleteCriticalSection(LPCRITICAL_SECTION section);
__declspec(dllimport) VOID WINAPI EnterCriticalSection(LPCRITICAL_SECTION section);
__declspec(dllimport) VOID WINAPI LeaveCriticalSection(LPCRITICAL_SECTION section);
__declspec(dllimport) BOOL WINAPI ResetEvent(HANDLE event);
__declspec(dllimport) BOOL WINAPI IsValidCodePage(UINT codePage);
__declspec(dllimport) DWORD WINAPI GetVersion(void);
__declspec(dllimport) BOOL WINAPI GetVersionExA(LPOSVERSIONINFOA info);
__declspec(dllimport) HMODULE WINAPI LoadLibraryExA(LPCSTR path, HANDLE file, DWORD flags);
__declspec(dllimport) HANDLE WINAPI OpenProcess(DWORD access, BOOL inherit, DWORD id);
__declspec(dllimport) DWORD WINAPI SearchPathA(LPCSTR path, LPCSTR file, LPCSTR extension, DWORD size, LPSTR buffer, LPSTR *filePart);
__declspec(dllimport) DWORD WINAPI GetTempPathA(DWORD size, LPSTR buffer);
__declspec(dllimport) DWORD WINAPI SetFilePointer(HANDLE file, LONG offset, LONG *high, DWORD method);
__declspec(dllimport) BOOL WINAPI GetFileInformationByHandle(HANDLE file, LPBY_HANDLE_FILE_INFORMATION info);
__declspec(dllimport) DWORD WINAPI GetFileType(HANDLE file);
__declspec(dllimport) BOOL WINAPI GetFileTime(HANDLE file, LPFILETIME creation, LPFILETIME access, LPFILETIME write);
__declspec(dllimport) BOOL WINAPI SetFileTime(HANDLE file, const FILETIME *creation, const FILETIME *access, const FILETIME *write);
__declspec(dllimport) BOOL WINAPI SetEndOfFile(HANDLE file);
__declspec(dllimport) BOOL WINAPI FlushFileBuffers(HANDLE file);
__declspec(dllimport) BOOL WINAPI DeviceIoControl(HANDLE device, DWORD code, LPVOID in, DWORD inSize, LPVOID out, DWORD outSize, LPDWORD returned, LPOVERLAPPED overlapped);
__declspec(dllimport) BOOL WINAPI FileTimeToSystemTime(const FILETIME *time, LPSYSTEMTIME system);
__declspec(dllimport) BOOL WINAPI SystemTimeToFileTime(const SYSTEMTIME *system, LPFILETIME time);
__declspec(dllimport) BOOL WINAPI FileTimeToLocalFileTime(const FILETIME *time, LPFILETIME local);
__declspec(dllimport) BOOL WINAPI LocalFileTimeToFileTime(const FILETIME *local, LPFILETIME time);
__declspec(dllimport) LONG WINAPI CompareFileTime(const FILETIME *a, const FILETIME *b);
__declspec(dllimport) VOID WINAPI GetSystemTime(LPSYSTEMTIME system);
__declspec(dllimport) BOOL WINAPI CopyFileA(LPCSTR source, LPCSTR destination, BOOL failIfExists);
__declspec(dllimport) BOOL WINAPI MoveFileExA(LPCSTR source, LPCSTR destination, DWORD flags);
__declspec(dllimport) DWORD WINAPI GetEnvironmentVariableA(LPCSTR name, LPSTR buffer, DWORD size);
__declspec(dllimport) BOOL WINAPI SetEnvironmentVariableA(LPCSTR name, LPCSTR value);
__declspec(dllimport) DWORD WINAPI ExpandEnvironmentStringsA(LPCSTR source, LPSTR buffer, DWORD size);
__declspec(dllimport) LPSTR WINAPI GetEnvironmentStringsA(void);
__declspec(dllimport) BOOL WINAPI FreeEnvironmentStringsA(LPSTR block);
__declspec(dllimport) BOOL WINAPI GetDiskFreeSpaceA(LPCSTR path, LPDWORD sectors, LPDWORD bytes, LPDWORD freeClusters, LPDWORD totalClusters);
__declspec(dllimport) UINT WINAPI GetDriveTypeA(LPCSTR path);
__declspec(dllimport) DWORD WINAPI GetProcessVersion(DWORD process);
__declspec(dllimport) UINT WINAPI SetErrorMode(UINT mode);

__declspec(dllimport) DWORD WINAPI ResumeThread(HANDLE thread);
__declspec(dllimport) BOOL WINAPI GetComputerNameA(LPSTR buffer, LPDWORD size);
__declspec(dllimport) BOOL WINAPI IsDBCSLeadByteEx(UINT codePage, BYTE test);
__declspec(dllimport) HANDLE WINAPI LocalAlloc(UINT flags, SIZE_T size);
__declspec(dllimport) LPVOID WINAPI VirtualAlloc(LPVOID address, SIZE_T size, DWORD type, DWORD protect);
__declspec(dllimport) BOOL WINAPI VirtualFree(LPVOID address, SIZE_T size, DWORD type);
__declspec(dllimport) BOOL WINAPI VirtualProtect(LPVOID address, SIZE_T size, DWORD protection, LPDWORD oldProtection);
__declspec(dllimport) SIZE_T WINAPI VirtualQuery(LPCVOID address, PMEMORY_BASIC_INFORMATION information, SIZE_T size);
__declspec(dllimport) BOOL WINAPI FlushInstructionCache(HANDLE process, LPCVOID address, SIZE_T size);
__declspec(dllimport) BOOL WINAPI FlushViewOfFile(LPCVOID address, SIZE_T size);
__declspec(dllimport) int WINAPI LCMapStringA(LCID locale, DWORD flags, LPCSTR source, int sourceLength, LPSTR destination, int destinationLength);
__declspec(dllimport) VOID WINAPI GlobalMemoryStatus(LPMEMORYSTATUS status);
__declspec(dllimport) BOOL WINAPI GetHandleInformation(HANDLE handle, LPDWORD flags);
__declspec(dllimport) int WINAPI lstrcmpiA(LPCSTR left, LPCSTR right);
__declspec(dllimport) BOOL WINAPI GetProcessAffinityMask(HANDLE process, DWORD_PTR *process_mask, DWORD_PTR *system_mask);
__declspec(dllimport) UINT WINAPI GetWindowsDirectoryA(LPSTR buffer, UINT size);
__declspec(dllimport) UINT WINAPI GetSystemDirectoryA(LPSTR buffer, UINT size);
__declspec(dllimport) VOID WINAPI DebugBreak(void);
__declspec(dllimport) DWORD WINAPI GetShortPathNameA(LPCSTR long_path, LPSTR short_path, DWORD capacity);
__declspec(dllimport) UINT WINAPI GetConsoleCP(void);
__declspec(dllimport) BOOL WINAPI GetCPInfo(UINT codepage, LPCPINFO info);
__declspec(dllimport) BOOL WINAPI SetStdHandle(DWORD which, HANDLE handle);
__declspec(dllimport) BOOL WINAPI SetConsoleTextAttribute(HANDLE console, WORD attributes);
__declspec(dllimport) BOOL WINAPI ReadConsoleA(HANDLE console, LPVOID buffer, DWORD count, LPDWORD read, LPVOID reserved);
__declspec(dllimport) BOOL WINAPI WriteConsoleA(HANDLE console, LPCVOID buffer, DWORD count, LPDWORD written, LPVOID reserved);
__declspec(dllimport) BOOL WINAPI LockFile(HANDLE file, DWORD low, DWORD high, DWORD length_low, DWORD length_high);
__declspec(dllimport) BOOL WINAPI UnlockFile(HANDLE file, DWORD low, DWORD high, DWORD length_low, DWORD length_high);
__declspec(dllimport) HANDLE WINAPI CreateFileMappingA(HANDLE file, LPSECURITY_ATTRIBUTES security, DWORD protect, DWORD size_high, DWORD size_low, LPCSTR name);
__declspec(dllimport) LPVOID WINAPI MapViewOfFile(HANDLE mapping, DWORD access, DWORD high, DWORD low, SIZE_T size);
__declspec(dllimport) BOOL WINAPI UnmapViewOfFile(LPCVOID address);
// SDK-owned legacy implementations where the system wide API may be a stub.
BOOL WINAPI ReadConsoleW(HANDLE console, LPVOID buffer, DWORD count, LPDWORD read, LPVOID reserved);
BOOL WINAPI LockFileEx(HANDLE file, DWORD flags, DWORD reserved, DWORD length_low, DWORD length_high, LPOVERLAPPED overlapped);
BOOL WINAPI UnlockFileEx(HANDLE file, DWORD reserved, DWORD length_low, DWORD length_high, LPOVERLAPPED overlapped);
HANDLE WINAPI CreateFileMappingW(HANDLE file, LPSECURITY_ATTRIBUTES security, DWORD protect, DWORD size_high, DWORD size_low, LPCWSTR name);
__declspec(dllimport) UINT WINAPI GetTempFileNameA(LPCSTR path, LPCSTR prefix, UINT unique, LPSTR result);
DWORD WINAPI GetLongPathNameW(LPCWSTR short_path, LPWSTR long_path, DWORD capacity);
LPWSTR WINAPI GetEnvironmentStringsW(void);
BOOL WINAPI FreeEnvironmentStringsW(LPWSTR block);
DWORD WINAPI GetShortPathNameW(LPCWSTR long_path, LPWSTR short_path, DWORD capacity);
DWORD WINAPI GetCurrentDirectoryW(DWORD capacity, LPWSTR buffer);
BOOL WINAPI SetCurrentDirectoryW(LPCWSTR path);
BOOL WINAPI SetFileAttributesW(LPCWSTR path, DWORD attributes);
BOOL WINAPI CreateDirectoryW(LPCWSTR path, LPSECURITY_ATTRIBUTES security);
BOOL WINAPI GetVersionExW(LPOSVERSIONINFOW info);
UINT WINAPI GetSystemDirectoryW(LPWSTR buffer, UINT size);
DWORD WINAPI SearchPathW(LPCWSTR path, LPCWSTR file, LPCWSTR extension, DWORD size, LPWSTR buffer, LPWSTR *filePart);
__declspec(dllimport) BOOL WINAPI GetProcessTimes(HANDLE process, LPFILETIME creation, LPFILETIME exit, LPFILETIME kernel, LPFILETIME user);
HMODULE WINAPI GetModuleHandleW(LPCWSTR name);
HMODULE WINAPI LoadLibraryW(LPCWSTR path);
HANDLE WINAPI CreateEventW(LPSECURITY_ATTRIBUTES security, BOOL manual, BOOL initial, LPCWSTR name);
HANDLE WINAPI CreateSemaphoreW(LPSECURITY_ATTRIBUTES security, LONG initial, LONG maximum, LPCWSTR name);
BOOL WINAPI GlobalMemoryStatusEx(LPMEMORYSTATUSEX status);
DWORD WINAPI FormatMessageW(DWORD flags, LPCVOID source, DWORD message, DWORD language, LPWSTR buffer, DWORD size, va_list *args);
BOOL WINAPI CreateProcessW(LPCWSTR application, LPWSTR command, LPSECURITY_ATTRIBUTES process_security, LPSECURITY_ATTRIBUTES thread_security, BOOL inherit, DWORD flags, LPVOID environment, LPCWSTR directory, LPSTARTUPINFOW startup, LPPROCESS_INFORMATION process);
BOOLEAN WINAPI CreateSymbolicLinkW(LPCWSTR name, LPCWSTR target, DWORD flags);
DWORD WINAPI GetFullPathNameW(LPCWSTR path, DWORD size, LPWSTR buffer, LPWSTR *filePart);
DWORD WINAPI GetTempPathW(DWORD size, LPWSTR buffer);
DWORD WINAPI GetFileAttributesW(LPCWSTR path);
HANDLE WINAPI CreateFileW(LPCWSTR name, DWORD access, DWORD share, LPSECURITY_ATTRIBUTES security, DWORD disposition, DWORD flags, HANDLE templateFile);
HANDLE WINAPI FindFirstFileW(LPCWSTR pattern, LPWIN32_FIND_DATAW data);
BOOL WINAPI FindNextFileW(HANDLE find, LPWIN32_FIND_DATAW data);
HMODULE WINAPI LoadLibraryExW(LPCWSTR path, HANDLE file, DWORD flags);
BOOL WINAPI InitOnceExecuteOnce(PINIT_ONCE once, PINIT_ONCE_FN callback, PVOID parameter, PVOID *context);

__declspec(dllimport) BOOL WINAPI GetConsoleMode(HANDLE handle, LPDWORD mode);
BOOL WINAPI WriteConsoleW(HANDLE handle, LPCVOID buffer,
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
__declspec(dllimport) INT WINAPI lstrlenA(LPCSTR string);
__declspec(dllimport) LPSTR WINAPI lstrcpyA(LPSTR destination, LPCSTR source);
__declspec(dllimport) LPSTR WINAPI lstrcatA(LPSTR destination, LPCSTR source);
__declspec(dllimport) LPSTR WINAPI lstrcpynA(LPSTR destination, LPCSTR source,
                                             INT capacity);
__declspec(dllimport) DWORD WINAPI GetPrivateProfileStringA(
    LPCSTR section, LPCSTR key, LPCSTR default_value, LPSTR buffer,
    DWORD capacity, LPCSTR filename);
__declspec(dllimport) LONG WINAPI InterlockedIncrement(volatile LONG *target);
__declspec(dllimport) VOID WINAPI OutputDebugStringA(LPCSTR lpOutputString);

#ifdef __cplusplus
} /* extern "C" */
#endif

#pragma pack(pop)

#endif /* __WIN95_SDK_WINBASE_H */
