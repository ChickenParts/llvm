// A freestanding Win32 client. The binary report has no CRT or UI dependency.
typedef unsigned int u32;
typedef void *handle;
#define WIN32 __declspec(dllimport) __stdcall
#define INVALID_HANDLE ((handle) - 1)

handle WIN32 CreateFileA(const char *, u32, u32, void *, u32, u32, handle);
int WIN32 DeviceIoControl(handle, u32, void *, u32, void *, u32, u32 *, void *);
int WIN32 WriteFile(handle, const void *, u32, u32 *, void *);
int WIN32 CloseHandle(handle);
int WIN32 CopyFileA(const char *, const char *, int);
u32 WIN32 GetLastError(void);
void WIN32 ExitProcess(u32);

struct response {
  u32 value, data, bss, control, invocation;
};

struct report {
  u32 code, error;
  struct response first, second, reopened;
};

static struct report result;

#ifndef VXD_DRIVE
#define VXD_DRIVE "C:"
#endif

static handle open_device(void) {
#ifdef STATIC_VXD
  return CreateFileA("\\\\.\\LLDVXD", 0, 0, 0, 3, 0, 0);
#else
  return CreateFileA("\\\\.\\" VXD_DRIVE "\\LLDVXD.VXD", 0, 0, 0, 3, 0x04000000,
                     0);
#endif
}

static int query(handle device, struct response *out) {
  u32 size = 0;
  return DeviceIoControl(device, 1, 0, 0, out, sizeof(*out), &size, 0) &&
         size == sizeof(*out);
}

void mainCRTStartup(void) {
#ifdef COPY_FROM_FLOPPY
  if (!CopyFileA("A:\\LLDVXD.VXD", "C:\\LLDVXD.VXD", 0)) {
    result.code = 7;
    goto report;
  }
#endif
#ifdef LOAD_FILLER
#ifdef COPY_FROM_FLOPPY
  if (!CopyFileA("A:\\FILLVXD.VXD", "C:\\FILLVXD.VXD", 0)) {
    result.code = 8;
    goto report;
  }
#endif
  handle filler = CreateFileA("\\\\.\\" VXD_DRIVE "\\FILLVXD.VXD", 0, 0, 0, 3,
                              0x04000000, 0);
  if (filler == INVALID_HANDLE) {
    result.code = 6;
    goto report;
  }
#endif
  handle first = open_device();
  if (first == INVALID_HANDLE) {
    result.code = 1;
    goto report;
  }
  if (!query(first, &result.first) || !query(first, &result.second)) {
    result.code = 2;
    goto report;
  }
  if (!CloseHandle(first)) {
    result.code = 3;
    goto report;
  }
  handle again = open_device();
  if (again == INVALID_HANDLE || !query(again, &result.reopened) ||
      !CloseHandle(again)) {
    result.code = 4;
    goto report;
  }
  if (result.first.value != 0x37c048bf ||
      result.second.value != result.first.value ||
      result.reopened.value != result.first.value ||
      result.first.data == result.first.bss || !result.first.control ||
      result.first.invocation != 1 ||
#ifdef BASIC_VXD
      result.second.invocation != 1 || result.reopened.invocation != 1
#else
      result.second.invocation != 2 ||
#ifdef STATIC_VXD
      result.reopened.invocation != 3
#else
      result.reopened.invocation != 1
#endif
#endif
  )
    result.code = 5;

report:
  if (result.code)
    result.error = GetLastError();
  handle file = CreateFileA("C:\\VXDRESULT.BIN", 0x40000000, 0, 0, 2, 0, 0);
  if (file != INVALID_HANDLE) {
    u32 size;
    WriteFile(file, &result, sizeof(result), &size, 0);
    CloseHandle(file);
  }
  ExitProcess(result.code);
}
