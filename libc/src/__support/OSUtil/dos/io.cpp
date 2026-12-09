// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "io.h"

#include "hdr/errno_macros.h"
#include "hdr/types/struct_timespec.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "include/llvm-libc-macros/dos/sys-stat-macros.h"
#include "include/llvm-libc-macros/file-seek-macros.h"
#include "src/__support/CPP/algorithm.h"
#include "src/__support/CPP/limits.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/fcntl/open.h"
#include "src/stdio/remove.h"
#include "src/stdio/rename.h"
#include "src/sys/stat/fstat.h"
#include "src/sys/stat/lstat.h"
#include "src/sys/stat/stat.h"
#include "src/time/time_utils.h"
#include "src/unistd/close.h"
#include "src/unistd/dup.h"
#include "src/unistd/dup2.h"
#include "src/unistd/fdatasync.h"
#include "src/unistd/ftruncate.h"
#include "src/unistd/fsync.h"
#include "src/unistd/getcwd.h"
#include "src/unistd/isatty.h"
#include "src/unistd/lseek.h"
#include "src/unistd/pread.h"
#include "src/unistd/pwrite.h"
#include "src/unistd/read.h"
#include "src/unistd/truncate.h"
#include "src/unistd/unlink.h"
#include "src/unistd/write.h"
#include "startup/dos/startup.h"

#include <dos32/bridge.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>
#include <utime.h>

extern "C" {
uint16_t __llvm_libc_dos_transfer_segment;
uint32_t __llvm_libc_dos_transfer_offset;
uint16_t __llvm_libc_dos_environment_segment;
void __llvm_libc_dos_dispatch_pending_signal(void);
int __llvm_libc_dos_get_psp(void);
}

namespace LIBC_NAMESPACE_DECL {
namespace {

// DPMI 0300h simulated real-mode interrupt register image.
struct __attribute__((packed)) RealModeRegisters {
  uint32_t edi, esi, ebp, reserved, ebx, edx, ecx, eax;
  uint16_t flags, es, ds, fs, gs, ip, cs, sp, ss;
};

static_assert(sizeof(RealModeRegisters) == 50);

int dosError(unsigned code) {
  switch (code) {
  case 1:
    return EINVAL;
  case 2:
  case 3:
  case 18:
    return ENOENT;
  case 4:
    return EMFILE;
  case 5:
  case 32:
  case 33:
    return EACCES;
  case 6:
    return EBADF;
  case 8:
    return ENOMEM;
  case 11:
    return ENOEXEC;
  case 19:
    return EROFS;
  case 39:
  case 112:
    return ENOSPC;
  case 80:
    return EEXIST;
  default:
    return EIO;
  }
}

int callDOS(RealModeRegisters &registers, bool *dos_called = nullptr) {
  if (dos_called)
    *dos_called = false;
  unsigned function = 0x0300;
  auto *frame = &registers;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(function), "+D"(frame)
               : "b"(0x21), "c"(0)
               : "cc", "memory");
  if (failed)
    return -EIO;
  if (dos_called)
    *dos_called = true;
  if (registers.flags & 1)
    return -dosError(registers.eax & 0xffff);
  return registers.eax & 0xffff;
}

// Keep the two documented "function unavailable" results separate from DOS
// path errors so callers fall back to 8.3 only when the LFN API is absent.
constexpr int DOS_LFN_UNSUPPORTED = -4096;

int callDOSLFN(RealModeRegisters &registers, bool *dos_called_out = nullptr) {
  // Older DOS versions leave the carry flag set when AH=71h is not present.
  // The LFN API also reports AX=7100h on implementations that recognize the
  // dispatch but do not implement a requested subfunction.
  registers.flags |= 1;
  bool dos_called = false;
  const int result = callDOS(registers, &dos_called);
  if (dos_called_out)
    *dos_called_out = dos_called;
  if (!dos_called)
    return result;
  const unsigned error = registers.eax & 0xffff;
  if ((registers.flags & 1) && (error == 0x7100 || error == 1))
    return DOS_LFN_UNSUPPORTED;
  return result;
}

void copyToTransfer(const void *buffer, size_t size, uint32_t offset = 0) {
  // FS retains the conventional loader selector. Restore ES before the
  // compiler accesses any extended-memory destination.
  auto destination = __llvm_libc_dos_transfer_offset + offset;
  asm volatile("pushl %%es\n\t"
               "pushl %%fs\n\t"
               "popl %%es\n\t"
               "rep movsb\n\t"
               "popl %%es"
               : "+D"(destination), "+S"(buffer), "+c"(size)
               :
               : "memory");
}

void copyFromTransfer(void *buffer, size_t size, uint32_t offset = 0) {
  auto source = __llvm_libc_dos_transfer_offset + offset;
  asm volatile("rep movsb %%fs:(%%esi), %%es:(%%edi)"
               : "+D"(buffer), "+S"(source), "+c"(size)
               :
               : "memory");
}

int fail(int error) {
  libc_errno = error;
  return -1;
}

bool validHandle(int fd) { return static_cast<unsigned>(fd) <= UINT16_MAX; }

constexpr int DOS_CHARACTER_DEVICE = 0x80;
constexpr int DOS_NULL_DEVICE = 0x04;

int handleDeviceInfo(int fd) {
  RealModeRegisters info{};
  info.eax = 0x4400;
  info.ebx = fd;
  const int result = callDOS(info);
  return result < 0 ? result : static_cast<uint16_t>(info.edx);
}

int handleRemoteInfo(int fd) {
  RealModeRegisters info{};
  info.eax = 0x440a;
  info.ebx = fd;
  const int result = callDOS(info);
  if (result < 0)
    return result;
  return (info.edx & 0x8000) != 0;
}

int handleReadiness(int fd, unsigned subfunction) {
  RealModeRegisters info{};
  info.eax = 0x4400 | subfunction;
  info.ebx = fd;
  const int result = callDOS(info);
  if (result < 0)
    return result == -EINVAL ? -ENOTSUP : result;

  const unsigned status = info.eax & 0xff;
  if (status != 0 && status != 0xff)
    return -EIO;
  return status == 0xff;
}

struct __attribute__((packed)) DosDTA {
  uint8_t reserved[21];
  uint8_t attributes;
  uint16_t time;
  uint16_t date;
  uint32_t size;
  char name[13];
};

static_assert(sizeof(DosDTA) == 43);
static_assert(offsetof(DosDTA, attributes) == 21);
static_assert(offsetof(DosDTA, time) == 22);
static_assert(offsetof(DosDTA, date) == 24);
static_assert(offsetof(DosDTA, size) == 26);

constexpr unsigned DOS_DTA_OFFSET = DOS32_TRANSFER_SIZE - sizeof(DosDTA);
constexpr unsigned DOS_TRUENAME_OFFSET = 512;
constexpr size_t DOS_TRUENAME_SIZE = 260;
constexpr unsigned DOS_LFN_FIND_DATA_OFFSET = 1024;
constexpr size_t DOS_MAX_TRACKED_HANDLES = 256;
mode_t DOSUmask = 0022;
constexpr char DOS_ZERO_FILL_BUFFER[DOS32_TRANSFER_SIZE] = {};
// A 256-byte raw read-ahead buffer per tracked DOS open file description
// limits buffered data to 64 KB. Text translation state remains per descriptor.
constexpr size_t DOS_TEXT_READ_BUFFER_SIZE = 256;
// DOS 6.22 has no attribute-by-handle setter or stable file ID query. The
// canonical path and identity hash below are therefore safe only while known
// mutations are mediated by this libc. Child execution invalidates the path
// keys; callers that mutate paths outside the SDK cannot rely on fchmod.
uint64_t DOSHandlePathIdentity[DOS_MAX_TRACKED_HANDLES] = {};
constexpr uint8_t DOS_FCHMOD_TARGET_NONE = 0;
constexpr uint8_t DOS_FCHMOD_TARGET_WRITABLE = 1;
constexpr uint8_t DOS_FCHMOD_TARGET_READ_ONLY = 2;
char DOSHandlePaths[DOS_MAX_TRACKED_HANDLES][dos::DOS_LFN_FIND_NAME_SIZE] = {};
bool DOSHandlePathValid[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandlePathSafe[DOS_MAX_TRACKED_HANDLES] = {};
uint8_t DOSHandleFchmodTargets[DOS_MAX_TRACKED_HANDLES] = {};

void clearHandlePath(int fd);
void duplicateHandlePath(int source_fd, int duplicate_fd);
bool DOSHandleAppend[DOS_MAX_TRACKED_HANDLES] = {};
int DOSHandleAccessFlags[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandleAccessFlagsInitialized[DOS_MAX_TRACKED_HANDLES] = {};
int DOSHandleDescriptorFlags[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandleNonblock[DOS_MAX_TRACKED_HANDLES] = {};
int DOSHandleMode[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandleModeInitialized[DOS_MAX_TRACKED_HANDLES] = {};

struct DOSHandleReadBuffer {
  char buffer[DOS_TEXT_READ_BUFFER_SIZE];
  size_t position;
  size_t size;
  bool buffer_full;
  bool pending_write_lf;
  bool pending_write_append;
  uint16_t pending_write_fd;
};

struct DOSHandleReadState {
  bool text_eof;
};

DOSHandleReadBuffer DOSHandleReadBuffers[DOS_MAX_TRACKED_HANDLES] = {};
DOSHandleReadState DOSHandleReads[DOS_MAX_TRACKED_HANDLES] = {};
// DOS duplicate handles share their underlying offset and raw read-ahead, but
// keep text translation state independently for each descriptor. Move the
// buffer when its owner closes.
uint16_t DOSHandleReadBufferOwners[DOS_MAX_TRACKED_HANDLES] = {};
uint16_t DOSHandleReadBufferReferences[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandleReadBufferInitialized[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandleReadBufferEnabled[DOS_MAX_TRACKED_HANDLES] = {};
bool DOSHandlePendingLFRetryCredit[DOS_MAX_TRACKED_HANDLES] = {};

unsigned readBufferOwner(unsigned index) {
  if (!DOSHandleReadBufferInitialized[index]) {
    DOSHandleReadBufferOwners[index] = index;
    DOSHandleReadBufferReferences[index] = 1;
    DOSHandleReadBufferInitialized[index] = true;
    DOSHandleReadBufferEnabled[index] = true;
    DOSHandleReads[index] = {};
  }
  return DOSHandleReadBufferOwners[index];
}

DOSHandleReadState &readState(int fd) {
  return DOSHandleReads[static_cast<unsigned>(fd)];
}

DOSHandleReadBuffer &readBuffer(int fd) {
  return DOSHandleReadBuffers[readBufferOwner(static_cast<unsigned>(fd))];
}

bool readBufferEnabled(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return false;
  readBufferOwner(index);
  return DOSHandleReadBufferEnabled[index];
}

void resetHandleReadStateGroup(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  const unsigned owner = readBufferOwner(index);
  auto &buffer = DOSHandleReadBuffers[owner];
  buffer.position = 0;
  buffer.size = 0;
  buffer.buffer_full = false;
  for (unsigned candidate = 0; candidate < DOS_MAX_TRACKED_HANDLES;
       ++candidate) {
    if (!DOSHandleReadBufferInitialized[candidate] ||
        DOSHandleReadBufferOwners[candidate] != owner)
      continue;
    auto &state = DOSHandleReads[candidate];
    state.text_eof = false;
  }
}

void releaseHandleReadBuffer(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (!DOSHandleReadBufferInitialized[index])
    return;

  const unsigned owner = DOSHandleReadBufferOwners[index];
  DOSHandleReadBufferInitialized[index] = false;
  DOSHandleReadBufferEnabled[index] = false;
  if (!DOSHandleReadBufferReferences[owner]) {
    if (index != owner)
      DOSHandleReadBuffers[index] = {};
    return;
  }

  const unsigned references = --DOSHandleReadBufferReferences[owner];
  if (!references) {
    DOSHandleReadBuffers[owner] = {};
    return;
  }
  if (index != owner) {
    DOSHandleReadBuffers[index] = {};
    return;
  }

  unsigned replacement = DOS_MAX_TRACKED_HANDLES;
  for (unsigned candidate = 0; candidate < DOS_MAX_TRACKED_HANDLES;
       ++candidate) {
    if (DOSHandleReadBufferInitialized[candidate] &&
        DOSHandleReadBufferOwners[candidate] == owner) {
      replacement = candidate;
      break;
    }
  }
  if (replacement == DOS_MAX_TRACKED_HANDLES) {
    DOSHandleReadBufferReferences[owner] = 0;
    DOSHandleReads[owner] = {};
    return;
  }

  DOSHandleReadBuffers[replacement] = DOSHandleReadBuffers[owner];
  DOSHandleReadBufferReferences[replacement] = references;
  DOSHandleReadBufferReferences[owner] = 0;
  for (unsigned candidate = 0; candidate < DOS_MAX_TRACKED_HANDLES; ++candidate)
    if (DOSHandleReadBufferInitialized[candidate] &&
        DOSHandleReadBufferOwners[candidate] == owner)
      DOSHandleReadBufferOwners[candidate] = replacement;
  DOSHandleReadBuffers[owner] = {};
}

void startHandleReadBufferGroup(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  releaseHandleReadBuffer(fd);
  DOSHandleReadBufferOwners[index] = index;
  DOSHandleReadBufferReferences[index] = 1;
  DOSHandleReadBufferInitialized[index] = true;
  DOSHandleReadBufferEnabled[index] = true;
  DOSHandleReadBuffers[index] = {};
  DOSHandleReads[index] = {};
  DOSHandlePendingLFRetryCredit[index] = false;
  DOSHandleNonblock[index] = false;
}

void duplicateHandleReadBuffer(int source_fd, int duplicate_fd) {
  const unsigned source_index = static_cast<unsigned>(source_fd);
  const unsigned duplicate_index = static_cast<unsigned>(duplicate_fd);
  releaseHandleReadBuffer(duplicate_fd);
  const unsigned owner = readBufferOwner(source_index);
  DOSHandleReadBufferOwners[duplicate_index] = owner;
  DOSHandleReadBufferReferences[duplicate_index] = 0;
  DOSHandleReadBufferInitialized[duplicate_index] = true;
  DOSHandleReadBufferReferences[owner]++;
  DOSHandleReadBufferEnabled[duplicate_index] =
      DOSHandleReadBufferEnabled[source_index];
  DOSHandleReads[duplicate_index] = {};
  DOSHandlePendingLFRetryCredit[duplicate_index] = false;
}

int handleMode(int fd) {
  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return O_BINARY;
  if (DOSHandleModeInitialized[index])
    return DOSHandleMode[index];
  return O_BINARY;
}

bool bufferedReadCanComplete(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES ||
      !DOSHandleReadBufferInitialized[index])
    return false;

  const unsigned owner = DOSHandleReadBufferOwners[index];
  const auto &buffer = DOSHandleReadBuffers[owner];
  if (DOSHandleReads[index].text_eof)
    return true;
  if (buffer.position >= buffer.size)
    return false;
  if (handleMode(fd) == O_BINARY)
    return true;

  const unsigned char next = buffer.buffer[buffer.position];
  return next != '\r' || buffer.position + 1 < buffer.size;
}

int previousHandleMode(int fd) {
  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return O_BINARY;
  if (DOSHandleModeInitialized[index])
    return DOSHandleMode[index];
  return index <= 2 ? O_TEXT : O_BINARY;
}

void resetHandleMode(int fd, int mode) {
  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return;
  DOSHandleMode[index] = mode;
  DOSHandleModeInitialized[index] = true;
  startHandleReadBufferGroup(fd);
}

void clearHandleMode(int fd) {
  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return;
  DOSHandleMode[index] = O_BINARY;
  DOSHandleModeInitialized[index] = false;
  DOSHandleReads[index] = {};
}

void duplicateHandleMetadata(int source_fd, int duplicate_fd) {
  const unsigned source_index = static_cast<unsigned>(source_fd);
  const unsigned duplicate_index = static_cast<unsigned>(duplicate_fd);
  if (duplicate_index >= DOS_MAX_TRACKED_HANDLES)
    return;

  if (source_index < DOS_MAX_TRACKED_HANDLES) {
    DOSHandlePathIdentity[duplicate_index] =
        DOSHandlePathIdentity[source_index];
    duplicateHandlePath(source_fd, duplicate_fd);
    DOSHandleAppend[duplicate_index] = DOSHandleAppend[source_index];
    DOSHandleAccessFlags[duplicate_index] =
        DOSHandleAccessFlags[source_index];
    DOSHandleAccessFlagsInitialized[duplicate_index] =
        DOSHandleAccessFlagsInitialized[source_index];
    DOSHandleDescriptorFlags[duplicate_index] = 0;
    DOSHandleNonblock[duplicate_index] = DOSHandleNonblock[source_index];
    DOSHandleMode[duplicate_index] = handleMode(source_fd);
    DOSHandleModeInitialized[duplicate_index] =
        DOSHandleModeInitialized[source_index];
    duplicateHandleReadBuffer(source_fd, duplicate_fd);
  } else {
    DOSHandlePathIdentity[duplicate_index] = 0;
    clearHandlePath(duplicate_fd);
    DOSHandleAppend[duplicate_index] = false;
    DOSHandleAccessFlags[duplicate_index] = O_RDWR;
    DOSHandleAccessFlagsInitialized[duplicate_index] = false;
    DOSHandleDescriptorFlags[duplicate_index] = 0;
    DOSHandleNonblock[duplicate_index] = false;
    DOSHandleMode[duplicate_index] = O_BINARY;
    DOSHandleModeInitialized[duplicate_index] = false;
    startHandleReadBufferGroup(duplicate_fd);
    DOSHandleReadBufferEnabled[duplicate_index] = false;
  }
}

void forgetHandleMetadata(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index < DOS_MAX_TRACKED_HANDLES) {
    DOSHandleAccessFlags[index] = O_RDWR;
    DOSHandleAccessFlagsInitialized[index] = false;
    DOSHandleDescriptorFlags[index] = 0;
    DOSHandleNonblock[index] = false;
  }
  const unsigned owner = readBufferOwner(index);
  auto &buffer = DOSHandleReadBuffers[owner];
  if (buffer.pending_write_lf && buffer.pending_write_fd == index)
    buffer.pending_write_fd = UINT16_MAX;
  DOSHandlePathIdentity[index] = 0;
  clearHandlePath(fd);
  DOSHandleAppend[index] = false;
  clearHandleMode(fd);
  DOSHandlePendingLFRetryCredit[index] = false;
  releaseHandleReadBuffer(fd);
}

struct FarPointer {
  uint16_t offset;
  uint16_t segment;
};

int setDTA(FarPointer pointer);

bool isPathSeparator(char c) { return c == '\\' || c == '/'; }

const char *afterDriveRootSeparators(const char *path) {
  if (!path[0] || path[1] != ':' || !isPathSeparator(path[2]))
    return nullptr;
  const char *end = path + 3;
  while (isPathSeparator(*end))
    ++end;
  return end;
}

int copyPathAt(const char *path, size_t offset, size_t limit,
               size_t *length_out = nullptr, bool AllowWildcards = false) {
  size_t length = 0;
  while (length < limit && path[length]) {
    if (!AllowWildcards && (path[length] == '*' || path[length] == '?'))
      return fail(EINVAL);
    ++length;
  }
  if (length == limit)
    return fail(EINVAL);
  if (!length)
    return fail(ENOENT);

  // Code that joins a DOS drive root from getcwd() with a slash can pass
  // paths such as C:\\/FILE.TXT. DOS accepts either separator but rejects
  // a repeated separator here. Keep the drive and its first separator.
  const char *after_root = afterDriveRootSeparators(path);
  if (after_root && after_root != path + 3) {
    copyToTransfer(path, 3, offset);
    copyToTransfer(after_root, length + 1 - (after_root - path), offset + 3);
    length -= after_root - (path + 3);
  } else {
    copyToTransfer(path, length + 1, offset);
  }
  if (length_out)
    *length_out = length;
  return 0;
}

int copyPath(const char *path, size_t limit = DOS32_TRANSFER_SIZE) {
  return copyPathAt(path, 0, limit);
}

struct __attribute__((packed)) DosFindEntry {
  uint8_t reserved[21];
  uint8_t attributes;
  uint16_t time;
  uint16_t date;
  uint32_t size;
  char name[13];
};

static_assert(sizeof(DosFindEntry) == 43);

// DOS LFN find calls use the WIN32_FIND_DATA layout, with OEM names and the
// legacy DOS date/time packed into the low 32 bits of the modification time.
struct __attribute__((packed)) DosLFNFindData {
  uint32_t attributes;
  uint64_t creation_time;
  uint64_t access_time;
  uint64_t modification_time;
  uint32_t size_high;
  uint32_t size_low;
  uint64_t reserved;
  char name[dos::DOS_LFN_FIND_NAME_SIZE];
  char short_name[13];
};

static_assert(sizeof(DosLFNFindData) == 317);
static_assert(DOS_LFN_FIND_DATA_OFFSET + sizeof(DosLFNFindData) <=
              DOS32_TRANSFER_SIZE);

enum class DOSFindMode : uint8_t { None, Legacy, LFN };

struct __attribute__((packed)) DOSFindState {
  uint32_t signature;
  uint16_t lfn_handle;
  DOSFindMode mode;
  uint8_t active;
  DosFindEntry dta;
};

constexpr uint32_t DOS_FIND_STATE_SIGNATURE = 0x464e4944; // "DINF"
static_assert(sizeof(DOSFindState) <= dos::DOS_LFN_FIND_STATE_SIZE);

int getCurrentDTA(FarPointer &previous) {
  RealModeRegisters registers{};
  registers.eax = 0x2f00;
  const int result = callDOS(registers);
  if (result < 0)
    return result;
  previous = {static_cast<uint16_t>(registers.ebx), registers.es};
  return 0;
}

int copyFindEntry(char *name, unsigned *attributes, void *state) {
  DosFindEntry entry{};
  copyFromTransfer(&entry, sizeof(entry), DOS_DTA_OFFSET);
  if (name)
    copyFromTransfer(name, sizeof(entry.name),
                     DOS_DTA_OFFSET + offsetof(DosFindEntry, name));
  if (attributes)
    *attributes = entry.attributes;
  if (state)
    copyFromTransfer(state, sizeof(entry), DOS_DTA_OFFSET);
  return 0;
}

int copyLFNFindEntry(char *name, size_t name_size, unsigned *attributes,
                     uint32_t *size, uint16_t *date, uint16_t *time) {
  DosLFNFindData entry{};
  copyFromTransfer(&entry, sizeof(entry), DOS_LFN_FIND_DATA_OFFSET);
  size_t length = 0;
  while (length < sizeof(entry.name) && entry.name[length])
    ++length;
  if (length == sizeof(entry.name))
    return fail(EIO);
  if (length + 1 > name_size)
    return fail(ERANGE);
  for (size_t index = 0; index <= length; ++index)
    name[index] = entry.name[index];
  *attributes = entry.attributes;
  if (size)
    *size = entry.size_low;
  if (date || time) {
    const uint32_t dos_time = static_cast<uint32_t>(entry.modification_time);
    if (date)
      *date = static_cast<uint16_t>(dos_time >> 16);
    if (time)
      *time = static_cast<uint16_t>(dos_time);
  }
  return 0;
}

void resetFindState(DOSFindState &state) { state = {}; }

// The LFN API returns a search handle from FindFirst and requires FindClose
// (71A1h) even when the caller stops before exhausting the directory.
int closeFindState(DOSFindState &state) {
  if (state.signature != DOS_FIND_STATE_SIGNATURE || !state.active)
    return 0;

  int error = 0;
  if (state.mode == DOSFindMode::LFN) {
    RealModeRegisters close{};
    close.eax = 0x71a1;
    close.ebx = state.lfn_handle;
    const int result = callDOSLFN(close);
    if (result == DOS_LFN_UNSUPPORTED)
      error = EIO;
    else if (result < 0)
      error = -result;
  }
  state.active = 0;
  state.mode = DOSFindMode::None;
  state.lfn_handle = 0;
  return error;
}

int legacyFindOperation(bool first, const char *pattern, void *state,
                        char *name, unsigned *attributes, uint32_t *size,
                        uint16_t *date, uint16_t *time, bool &dos_error,
                        unsigned &dos_error_code) {
  dos_error = false;
  dos_error_code = 0;
  if (first) {
    if (copyPathAt(pattern, 0, DOS_DTA_OFFSET, nullptr,
                   /*AllowWildcards=*/true) < 0)
      return -1;
  } else {
    copyToTransfer(state, sizeof(DosFindEntry), DOS_DTA_OFFSET);
  }

  FarPointer previous{};
  const int get_dta_result = getCurrentDTA(previous);
  if (get_dta_result < 0)
    return fail(-get_dta_result);
  const FarPointer search_dta{DOS_DTA_OFFSET,
                              __llvm_libc_dos_transfer_segment};
  const int set_dta_result = setDTA(search_dta);
  if (set_dta_result < 0) {
    const int restore_result = setDTA(previous);
    return fail(restore_result < 0 ? -restore_result : -set_dta_result);
  }

  RealModeRegisters search{};
  search.eax = first ? 0x4e00 : 0x4f00;
  if (first)
    search.ecx = 0x37; // Read-only, hidden, system, directory, and archive.
  search.ds = __llvm_libc_dos_transfer_segment;
  bool dos_called = false;
  const int search_result = callDOS(search, &dos_called);
  if (search_result >= 0) {
    copyFindEntry(name, attributes, state);
    DosFindEntry entry{};
    copyFromTransfer(&entry, sizeof(entry), DOS_DTA_OFFSET);
    if (size)
      *size = entry.size;
    if (date)
      *date = entry.date;
    if (time)
      *time = entry.time;
  }
  const int restore_result = setDTA(previous);
  if (restore_result < 0)
    return fail(-restore_result);

  if (search_result < 0) {
    dos_error = dos_called && (search.flags & 1);
    if (dos_error)
      dos_error_code = search.eax & 0xffff;
    return dos_error ? search_result : fail(-search_result);
  }
  return 0;
}

int legacyFindFirst(const char *pattern, DOSFindState &state, char *name,
                    unsigned *attributes, uint32_t *size, uint16_t *date,
                    uint16_t *time) {
  bool dos_error = false;
  unsigned dos_error_code = 0;
  const int result = legacyFindOperation(true, pattern, &state.dta, name,
                                         attributes, size, date, time,
                                         dos_error, dos_error_code);
  if (result < 0) {
    if (dos_error && dos_error_code == 18)
      return 1;
    return dos_error ? fail(-result) : -1;
  }
  state.signature = DOS_FIND_STATE_SIGNATURE;
  state.mode = DOSFindMode::Legacy;
  state.active = 1;
  return 0;
}

int legacyFindNext(DOSFindState &state, char *name, unsigned *attributes,
                   uint32_t *size, uint16_t *date, uint16_t *time) {
  bool dos_error = false;
  unsigned dos_error_code = 0;
  const int result = legacyFindOperation(false, nullptr, &state.dta, name,
                                         attributes, size, date, time,
                                         dos_error, dos_error_code);
  if (result < 0) {
    state.active = 0;
    state.mode = DOSFindMode::None;
    if (dos_error && dos_error_code == 18)
      return 1;
    return dos_error ? fail(-result) : -1;
  }
  return 0;
}

int copyCanonicalPath(char *result, size_t result_size, unsigned offset) {
  char canonical[DOS_TRUENAME_SIZE];
  copyFromTransfer(canonical, sizeof(canonical), offset);
  size_t length = 0;
  while (length < sizeof(canonical) && canonical[length])
    ++length;
  if (length == sizeof(canonical))
    return fail(EIO);
  if (length >= result_size)
    return fail(ERANGE);
  for (size_t index = 0; index < length; ++index) {
    char character = canonical[index];
    if (character == '/')
      character = '\\';
    if (character >= 'a' && character <= 'z')
      character = static_cast<char>(character - 'a' + 'A');
    result[index] = character;
  }
  result[length] = '\0';
  return 0;
}

int trueName(const char *path, char *result, size_t result_size) {
  if (!result || result_size == 0 ||
      copyPathAt(path, 0, DOS_LFN_FIND_DATA_OFFSET) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.eax = 0x7160;
  registers.ecx = 0x8002; // Canonical long path; retain a substituted drive.
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.esi = 0;
  registers.es = __llvm_libc_dos_transfer_segment;
  registers.edi = DOS_LFN_FIND_DATA_OFFSET;
  bool dos_called = false;
  const int lfn_result = callDOSLFN(registers, &dos_called);
  if (lfn_result == DOS_LFN_UNSUPPORTED) {
    if (copyPathAt(path, 0, DOS_TRUENAME_OFFSET) < 0)
      return -1;
    registers = {};
    registers.eax = 0x6000;
    registers.ds = __llvm_libc_dos_transfer_segment;
    registers.esi = 0;
    registers.es = __llvm_libc_dos_transfer_segment;
    registers.edi = DOS_TRUENAME_OFFSET;
    const int call_result = callDOS(registers);
    if (call_result < 0)
      return fail(-call_result);
    return copyCanonicalPath(result, result_size, DOS_TRUENAME_OFFSET);
  }
  if (lfn_result == -ENOENT && dos_called && (registers.flags & 1) &&
      ((registers.eax & 0xffff) == 2 ||
       (registers.eax & 0xffff) == 3)) {
    // CL=2 resolves an existing path to its on-disk spelling. CL=0 performs
    // DOS lexical truename processing and also accepts a not-yet-created leaf,
    // as required by callers that save a canonical path for later cleanup.
    registers = {};
    registers.eax = 0x7160;
    registers.ecx = 0x8000;
    registers.ds = __llvm_libc_dos_transfer_segment;
    registers.esi = 0;
    registers.es = __llvm_libc_dos_transfer_segment;
    registers.edi = DOS_LFN_FIND_DATA_OFFSET;
    const int lexical_result = callDOSLFN(registers);
    if (lexical_result < 0)
      return fail(-lexical_result);
    return copyCanonicalPath(result, result_size, DOS_LFN_FIND_DATA_OFFSET);
  }
  if (lfn_result < 0)
    return fail(-lfn_result);

  return copyCanonicalPath(result, result_size, DOS_LFN_FIND_DATA_OFFSET);
}

int fchmodCanonicalPath(const char *path, char *result, size_t result_size) {
  if (!result || result_size == 0 ||
      copyPathAt(path, 0, DOS_LFN_FIND_DATA_OFFSET) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.eax = 0x7160;
  registers.ecx = 0x0002; // Canonical path without SUBST preservation.
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.esi = 0;
  registers.es = __llvm_libc_dos_transfer_segment;
  registers.edi = DOS_LFN_FIND_DATA_OFFSET;
  bool dos_called = false;
  const int lfn_result = callDOSLFN(registers, &dos_called);
  if (lfn_result == DOS_LFN_UNSUPPORTED)
    return trueName(path, result, result_size);
  if (lfn_result == -ENOENT && dos_called && (registers.flags & 1) &&
      ((registers.eax & 0xffff) == 2 || (registers.eax & 0xffff) == 3)) {
    // The existing-path form can reject a missing leaf. Use lexical
    // canonicalization in that case; callers validate identity before use.
    registers = {};
    registers.eax = 0x7160;
    registers.ecx = 0x0000;
    registers.ds = __llvm_libc_dos_transfer_segment;
    registers.esi = 0;
    registers.es = __llvm_libc_dos_transfer_segment;
    registers.edi = DOS_LFN_FIND_DATA_OFFSET;
    const int lexical_result = callDOSLFN(registers);
    if (lexical_result < 0)
      return fail(-lexical_result);
    return copyCanonicalPath(result, result_size, DOS_LFN_FIND_DATA_OFFSET);
  }
  if (lfn_result < 0)
    return fail(-lfn_result);
  return copyCanonicalPath(result, result_size, DOS_LFN_FIND_DATA_OFFSET);
}

int shortName(const char *path, char *result, size_t result_size) {
  if (!result || result_size == 0 ||
      copyPathAt(path, 0, DOS_LFN_FIND_DATA_OFFSET) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.eax = 0x7160;
  registers.ecx = 0x8001; // Canonical short path; retain a substituted drive.
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.esi = 0;
  registers.es = __llvm_libc_dos_transfer_segment;
  registers.edi = DOS_LFN_FIND_DATA_OFFSET;
  const int lfn_result = callDOSLFN(registers);
  if (lfn_result == DOS_LFN_UNSUPPORTED)
    return DOS_LFN_UNSUPPORTED;
  if (lfn_result < 0)
    return fail(-lfn_result);
  return copyCanonicalPath(result, result_size, DOS_LFN_FIND_DATA_OFFSET);
}

uint64_t pathIdentity(const char *path) {
  char canonical[DOS_TRUENAME_SIZE];
  size_t length = 0;
  const int saved_errno = libc_errno;
  int resolve_result = shortName(path, canonical, sizeof(canonical));
  if (resolve_result == DOS_LFN_UNSUPPORTED)
    resolve_result = trueName(path, canonical, sizeof(canonical));
  if (resolve_result == 0) {
    while (canonical[length])
      ++length;
  } else {
    // TrueName is part of DOS 2.x and later. If a nonconforming DOS kernel
    // rejects it, retain a deterministic name-based identity rather than
    // returning the all-zero inode identity.
    libc_errno = saved_errno;
    while (length < sizeof(canonical) - 1 && path[length]) {
      char character = path[length];
      if (character == '/')
        character = '\\';
      if (character >= 'a' && character <= 'z')
        character = static_cast<char>(character - 'a' + 'A');
      canonical[length++] = character;
    }
    canonical[length] = '\0';
  }

  uint64_t hash = 14695981039346656037ULL;
  for (size_t index = 0; index < length; ++index) {
    hash ^= static_cast<unsigned char>(canonical[index]);
    hash *= 1099511628211ULL;
  }
  return hash ? hash : 1;
}

bool sameDOSPath(const char *left, const char *right) {
  size_t index = 0;
  while (left[index] && left[index] == right[index])
    ++index;
  return left[index] == right[index];
}

void setHandlePath(int fd, const char *path) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return;
  DOSHandlePaths[index][0] = '\0';
  DOSHandlePathValid[index] = false;
  DOSHandlePathSafe[index] = false;
  DOSHandleFchmodTargets[index] = DOS_FCHMOD_TARGET_NONE;
  const int saved_errno = libc_errno;
  if (fchmodCanonicalPath(path, DOSHandlePaths[index],
                          sizeof(DOSHandlePaths[index])) == 0) {
    DOSHandlePathValid[index] = true;
    DOSHandlePathSafe[index] = true;
  } else {
    DOSHandlePaths[index][0] = '\0';
  }
  libc_errno = saved_errno;
}

void clearHandlePath(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return;
  DOSHandlePaths[index][0] = '\0';
  DOSHandlePathValid[index] = false;
  DOSHandlePathSafe[index] = false;
  DOSHandleFchmodTargets[index] = DOS_FCHMOD_TARGET_NONE;
}

void duplicateHandlePath(int source_fd, int duplicate_fd) {
  const unsigned source_index = static_cast<unsigned>(source_fd);
  const unsigned duplicate_index = static_cast<unsigned>(duplicate_fd);
  if (duplicate_index >= DOS_MAX_TRACKED_HANDLES)
    return;
  if (source_index >= DOS_MAX_TRACKED_HANDLES) {
    clearHandlePath(duplicate_fd);
    return;
  }
  for (size_t index = 0; index < dos::DOS_LFN_FIND_NAME_SIZE; ++index) {
    DOSHandlePaths[duplicate_index][index] =
        DOSHandlePaths[source_index][index];
    if (!DOSHandlePaths[source_index][index])
      break;
  }
  DOSHandlePathValid[duplicate_index] = DOSHandlePathValid[source_index];
  DOSHandlePathSafe[duplicate_index] = DOSHandlePathSafe[source_index];
  DOSHandleFchmodTargets[duplicate_index] =
      DOSHandleFchmodTargets[source_index];
}

void inheritHandleFchmodTarget(int fd) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES || !DOSHandlePathValid[index] ||
      !DOSHandlePathSafe[index])
    return;
  for (unsigned candidate = 0; candidate < DOS_MAX_TRACKED_HANDLES;
       ++candidate) {
    if (candidate == index || !DOSHandlePathValid[candidate] ||
        !DOSHandlePathSafe[candidate] ||
        DOSHandleFchmodTargets[candidate] == DOS_FCHMOD_TARGET_NONE ||
        !sameDOSPath(DOSHandlePaths[index], DOSHandlePaths[candidate]))
      continue;
    DOSHandleFchmodTargets[index] = DOSHandleFchmodTargets[candidate];
    return;
  }
}

void setHandleFchmodTarget(int fd, uint8_t target) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return;
  for (unsigned candidate = 0; candidate < DOS_MAX_TRACKED_HANDLES; ++candidate)
    if (candidate == index ||
        (DOSHandlePathValid[candidate] && DOSHandlePathSafe[candidate] &&
         sameDOSPath(DOSHandlePaths[index], DOSHandlePaths[candidate])))
      DOSHandleFchmodTargets[candidate] = target;
}

void invalidateHandlePathsForExec() {
  for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index) {
    if (!DOSHandlePathValid[index])
      continue;
    DOSHandlePathValid[index] = false;
    DOSHandlePathSafe[index] = false;
  }
}

void invalidateHandlePath(const char *path) {
  for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index) {
    if (!DOSHandlePathValid[index] || !sameDOSPath(path, DOSHandlePaths[index]))
      continue;
    DOSHandlePathValid[index] = false;
    DOSHandlePathSafe[index] = false;
    DOSHandleFchmodTargets[index] = DOS_FCHMOD_TARGET_NONE;
  }
}

void invalidateHandlePathIdentity(uint64_t identity) {
  for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index) {
    if (DOSHandlePathIdentity[index] != identity)
      continue;
    DOSHandlePathValid[index] = false;
    DOSHandlePathSafe[index] = false;
    DOSHandleFchmodTargets[index] = DOS_FCHMOD_TARGET_NONE;
  }
}

void updateHandlePathsForRename(const char *from, const char *to,
                                uint64_t from_identity, uint64_t to_identity) {
  for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index) {
    if (DOSHandlePathIdentity[index] == from_identity)
      DOSHandlePathIdentity[index] = to_identity;
    if (!DOSHandlePathValid[index] || !sameDOSPath(from, DOSHandlePaths[index]))
      continue;
    size_t character = 0;
    for (; character < dos::DOS_LFN_FIND_NAME_SIZE - 1 && to[character];
         ++character)
      DOSHandlePaths[index][character] = to[character];
    DOSHandlePaths[index][character] = '\0';
    if (to[character]) {
      DOSHandlePathValid[index] = false;
      DOSHandlePathSafe[index] = false;
      DOSHandleFchmodTargets[index] = DOS_FCHMOD_TARGET_NONE;
    }
  }
}

struct ExecParameters {
  uint16_t environment;
  FarPointer tail;
  FarPointer first_fcb;
  FarPointer second_fcb;
};

static_assert(sizeof(ExecParameters) == 14);

struct ExecTransfer {
  ExecParameters parameters;
  char tail[DOS32_PSP_TAIL_SIZE];
  char first_fcb[37];
  char second_fcb[37];
  char path[DOS32_TRANSFER_SIZE - sizeof(ExecParameters) - DOS32_PSP_TAIL_SIZE -
            2 * 37];
};

static_assert(sizeof(ExecTransfer) == DOS32_TRANSFER_SIZE);

// DPMI descriptor operations use the same base/limit representation as the
// loader's selectors, but map a short DOS real-mode memory range for JFT
// access while EXEC is in progress.
class TemporaryDosMemorySelector {
  uint16_t selector = 0;

  int setBase(uint32_t base) {
    uint16_t ax = 0x0007;
    uint16_t bx = selector;
    uint16_t cx = base >> 16;
    uint16_t dx = base;
    unsigned char failed;
    asm volatile("int $0x31\n\tsetc %0"
                 : "=m"(failed), "+a"(ax), "+b"(bx), "+c"(cx),
                   "+d"(dx)
                 :
                 : "cc", "memory");
    return failed ? -EIO : 0;
  }

  int setLimit(uint32_t limit) {
    uint16_t ax = 0x0008;
    uint16_t bx = selector;
    uint16_t cx = limit >> 16;
    uint16_t dx = limit;
    unsigned char failed;
    asm volatile("int $0x31\n\tsetc %0"
                 : "=m"(failed), "+a"(ax), "+b"(bx), "+c"(cx),
                   "+d"(dx)
                 :
                 : "cc", "memory");
    return failed ? -EIO : 0;
  }

  int setAccessRights() {
    uint16_t code_selector;
    asm volatile("movw %%cs, %0" : "=r"(code_selector));
    uint16_t ax = 0x0009;
    uint16_t bx = selector;
    uint16_t cx = 0x0092 | ((code_selector & 3) << 5);
    uint16_t dx = 0;
    unsigned char failed;
    asm volatile("int $0x31\n\tsetc %0"
                 : "=m"(failed), "+a"(ax), "+b"(bx), "+c"(cx),
                   "+d"(dx)
                 :
                 : "cc", "memory");
    return failed ? -EIO : 0;
  }

public:
  TemporaryDosMemorySelector() = default;
  TemporaryDosMemorySelector(const TemporaryDosMemorySelector &) = delete;
  TemporaryDosMemorySelector &
  operator=(const TemporaryDosMemorySelector &) = delete;

  ~TemporaryDosMemorySelector() { release(); }

  int create(uint32_t base, uint32_t limit) {
    uint16_t ax = 0x0000;
    uint16_t cx = 1;
    unsigned char failed;
    asm volatile("int $0x31\n\tsetc %0"
                 : "=m"(failed), "+a"(ax), "+c"(cx)
                 :
                 : "cc", "memory");
    if (failed || !ax)
      return -ENOMEM;
    selector = ax;

    const int base_result = setBase(base);
    const int limit_result = base_result < 0 ? 0 : setLimit(limit);
    const int rights_result =
        base_result < 0 || limit_result < 0 ? 0 : setAccessRights();
    if (base_result < 0 || limit_result < 0 || rights_result < 0) {
      release();
      return -EIO;
    }
    return 0;
  }

  int release() {
    if (!selector)
      return 0;
    uint16_t ax = 0x0001;
    uint16_t bx = selector;
    uint16_t cx = 0;
    uint16_t dx = 0;
    unsigned char failed;
    asm volatile("int $0x31\n\tsetc %0"
                 : "=m"(failed), "+a"(ax), "+b"(bx), "+c"(cx),
                   "+d"(dx)
                 :
                 : "cc", "memory");
    selector = 0;
    return failed ? -EIO : 0;
  }

  uint16_t get() const { return selector; }
};

void copyFromDosSelector(uint16_t selector, uint32_t offset, void *buffer,
                         size_t size) {
  asm volatile("pushl %%fs\n\t"
               "movw %w[selector], %%fs\n\t"
               "rep movsb %%fs:(%%esi), %%es:(%%edi)\n\t"
               "popl %%fs"
               : "+D"(buffer), "+S"(offset), "+c"(size)
               : [selector] "r"(selector)
               : "memory");
}

void copyToDosSelector(uint16_t selector, uint32_t offset,
                       const void *buffer, size_t size) {
  asm volatile("pushl %%es\n\t"
               "movw %w[selector], %%es\n\t"
               "rep movsb\n\t"
               "popl %%es"
               : "+D"(offset), "+S"(buffer), "+c"(size)
               : [selector] "r"(selector)
               : "memory");
}

struct CloexecJFTFilter {
  TemporaryDosMemorySelector selector;
  uint16_t table_size = 0;
  uint8_t saved[DOS_MAX_TRACKED_HANDLES] = {};
  bool changed[DOS_MAX_TRACKED_HANDLES] = {};
  bool active = false;

  int excludeMarkedHandles() {
    bool any_marked = false;
    for (unsigned fd = 0; fd < DOS_MAX_TRACKED_HANDLES; ++fd)
      any_marked |= (DOSHandleDescriptorFlags[fd] & FD_CLOEXEC) != 0;
    if (!any_marked)
      return 0;

    const int psp = __llvm_libc_dos_get_psp();
    if (psp < 0)
      return -libc_errno;

    TemporaryDosMemorySelector psp_selector;
    const int psp_map =
        psp_selector.create(static_cast<uint32_t>(psp) << 4, 0x37);
    if (psp_map < 0)
      return psp_map;
    uint16_t table_fields[3] = {};
    copyFromDosSelector(psp_selector.get(), 0x32, table_fields,
                        sizeof(table_fields));
    const int psp_release = psp_selector.release();
    if (psp_release < 0)
      return psp_release;

    const uint16_t available = table_fields[0];
    const uint16_t table_offset = table_fields[1];
    const uint16_t table_segment = table_fields[2];
    // DOS 3+ stores the JFT size at PSP:32h and its far pointer at PSP:34h.
    if (!available || !table_segment)
      return -EIO;
    table_size = available < DOS_MAX_TRACKED_HANDLES
                     ? available
                     : DOS_MAX_TRACKED_HANDLES;
    for (unsigned fd = table_size; fd < DOS_MAX_TRACKED_HANDLES; ++fd)
      if (DOSHandleDescriptorFlags[fd] & FD_CLOEXEC)
        return -EIO;

    const uint32_t linear_address =
        (static_cast<uint32_t>(table_segment) << 4) + table_offset;
    const int jft_map = selector.create(linear_address, table_size - 1);
    if (jft_map < 0)
      return jft_map;

    uint8_t entries[DOS_MAX_TRACKED_HANDLES] = {};
    copyFromDosSelector(selector.get(), 0, entries, table_size);
    bool any_changed = false;
    for (unsigned fd = 0; fd < table_size; ++fd) {
      if (!(DOSHandleDescriptorFlags[fd] & FD_CLOEXEC))
        continue;
      if (entries[fd] == 0xff)
        return -EBADF;
      saved[fd] = entries[fd];
      changed[fd] = true;
      entries[fd] = 0xff;
      any_changed = true;
    }
    if (!any_changed)
      return -EIO;

    // EXEC copies the current PSP's JFT; FFh entries are closed and are not
    // inherited by the child. Keep the parent slots for restoration below.
    for (unsigned fd = 0; fd < table_size; ++fd)
      if (changed[fd])
        copyToDosSelector(selector.get(), fd, &entries[fd], 1);
    active = true;
    return 0;
  }

  int restore() {
    if (!active)
      return 0;
    for (unsigned fd = 0; fd < table_size; ++fd)
      if (changed[fd])
        copyToDosSelector(selector.get(), fd, &saved[fd], 1);
    active = false;
    return selector.release();
  }
};

struct timespec dosDateTime(uint16_t date, uint16_t time) {
  struct timespec result{};
  const unsigned month = (date >> 5) & 0xf;
  const unsigned day = date & 0x1f;
  const unsigned hour = (time >> 11) & 0x1f;
  const unsigned minute = (time >> 5) & 0x3f;
  const unsigned second = (time & 0x1f) * 2;
  if (!date || month == 0 || month > 12 || day == 0 || day > 31 || hour > 23 ||
      minute > 59 || second > 59)
    return result;

  struct tm calendar{};
  calendar.tm_year = ((date >> 9) & 0x7f) + 80;
  calendar.tm_mon = month - 1;
  calendar.tm_mday = day;
  calendar.tm_hour = hour;
  calendar.tm_min = minute;
  calendar.tm_sec = second;
  const auto seconds = time_utils::mktime_internal(&calendar);
  if (seconds)
    result.tv_sec = *seconds;
  return result;
}

void initializeStat(struct stat *statbuf, uint8_t attributes, bool character,
                    off_t size, struct timespec modified) {
  *statbuf = {};
  const bool directory = attributes & 0x10;
  const bool readonly = attributes & 0x01;
  // DOS has no owner, link count, or stable inode. It stores only modification
  // time, so use that value for all three POSIX timestamps.
  statbuf->st_mode = (character ? 0020000 : directory ? 0040000 : 0100000) |
                     (directory ? (readonly ? 0555 : 0777)
                                : (readonly ? 0444 : 0666));
  statbuf->st_nlink = 1;
  statbuf->st_uid = 0;
  statbuf->st_gid = 0;
  statbuf->st_size = size;
  statbuf->st_atim = modified;
  statbuf->st_mtim = modified;
  statbuf->st_ctim = modified;
  statbuf->st_blksize = 512;
  statbuf->st_blocks = size / 512 + (size % 512 != 0);
}

int seekDOSHandle(int fd, unsigned origin, uint32_t offset,
                  uint32_t &position) {
  RealModeRegisters seek{};
  seek.eax = 0x4200 | origin;
  seek.ebx = fd;
  seek.ecx = offset >> 16;
  seek.edx = offset & 0xffff;
  const int result = callDOS(seek);
  if (result < 0)
    return result;
  position = ((seek.edx & 0xffff) << 16) | static_cast<unsigned>(result);
  return 0;
}

int setDTA(FarPointer pointer) {
  RealModeRegisters registers{};
  registers.eax = 0x1a00;
  registers.ds = pointer.segment;
  registers.edx = pointer.offset;
  return callDOS(registers);
}

int getLFNAttributes(const char *path, uint8_t &path_attributes) {
  if (copyPath(path) < 0)
    return -1;
  RealModeRegisters attributes{};
  attributes.eax = 0x7143;
  attributes.ebx = 0; // Get attributes.
  attributes.ds = __llvm_libc_dos_transfer_segment;
  attributes.edx = 0;
  const int result = callDOSLFN(attributes);
  if (result == DOS_LFN_UNSUPPORTED)
    return DOS_LFN_UNSUPPORTED;
  if (result < 0)
    return fail(-result);
  path_attributes = static_cast<uint8_t>(attributes.ecx);
  return 0;
}

int setDOSReadOnly(const char *path, bool read_only, bool lfn) {
  if (copyPath(path) < 0)
    return -1;

  RealModeRegisters attributes{};
  attributes.eax = lfn ? 0x7143 : 0x4300;
  attributes.ds = __llvm_libc_dos_transfer_segment;
  int result = lfn ? callDOSLFN(attributes) : callDOS(attributes);
  if (result < 0)
    return result == DOS_LFN_UNSUPPORTED ? result : fail(-result);

  // DOS sets archive, system, hidden, and read-only in this call.
  const unsigned original = attributes.ecx & 0x27;
  const unsigned updated = (original & ~1u) | static_cast<unsigned>(read_only);
  if (updated == original)
    return 0;

  attributes = {};
  attributes.eax = lfn ? 0x7143 : 0x4301;
  attributes.ebx = 1; // LFN set attributes subfunction.
  attributes.ecx = updated;
  attributes.ds = __llvm_libc_dos_transfer_segment;
  result = lfn ? callDOSLFN(attributes) : callDOS(attributes);
  if (result < 0)
    return result == DOS_LFN_UNSUPPORTED ? result : fail(-result);
  return 0;
}

bool isRootPath(const char *path) {
  if (isPathSeparator(path[0]))
    return path[1] == '\0';
  const char *after_root = afterDriveRootSeparators(path);
  return after_root && *after_root == '\0';
}

int statPathLegacy(const char *path, struct stat *statbuf) {
  if (copyPath(path, DOS_DTA_OFFSET) < 0)
    return -1;

  RealModeRegisters attributes{};
  attributes.eax = 0x4300;
  attributes.ds = __llvm_libc_dos_transfer_segment;
  const int attribute_result = callDOS(attributes);
  if (attribute_result < 0)
    return fail(-attribute_result);
  const auto path_attributes = static_cast<uint8_t>(attributes.ecx);

  // A successful attribute query identifies the root itself. FindFirst can
  // instead return the first entry in the root, which has unrelated metadata.
  if (isRootPath(path)) {
    initializeStat(statbuf, path_attributes | 0x10, false, 0, {});
    return 0;
  }

  RealModeRegisters current_dta{};
  current_dta.eax = 0x2f00;
  const int get_dta_result = callDOS(current_dta);
  if (get_dta_result < 0)
    return fail(-get_dta_result);
  const FarPointer previous_dta = {
      static_cast<uint16_t>(current_dta.ebx), current_dta.es};
  const int set_dta_result =
      setDTA({DOS_DTA_OFFSET, __llvm_libc_dos_transfer_segment});
  if (set_dta_result < 0) {
    const int restore_result = setDTA(previous_dta);
    return fail(restore_result < 0 ? -restore_result : -set_dta_result);
  }

  RealModeRegisters search{};
  search.eax = 0x4e00;
  search.ecx = 0x37; // Read-only, hidden, system, directory, and archive.
  search.ds = __llvm_libc_dos_transfer_segment;
  const int search_result = callDOS(search);
  DosDTA entry{};
  if (search_result >= 0)
    copyFromTransfer(&entry, sizeof(entry), DOS_DTA_OFFSET);
  const int restore_result = setDTA(previous_dta);
  if (restore_result < 0)
    return fail(-restore_result);

  if (search_result < 0) {
    if (search_result == -ENOENT && (path_attributes & 0x10)) {
      initializeStat(statbuf, path_attributes, false, 0, {});
      return 0;
    }
    return fail(-search_result);
  }
  initializeStat(statbuf, entry.attributes, false,
                 static_cast<off_t>(entry.size),
                 dosDateTime(entry.date, entry.time));
  return 0;
}

int statPathViaAlias(const char *path, struct stat *statbuf) {
  // Some hosts implement long-to-short name conversion without LFN
  // attributes or FindFirst. Query DOS metadata using the resolved alias.
  char alias[DOS_TRUENAME_SIZE];
  const int result = shortName(path, alias, sizeof(alias));
  if (result == DOS_LFN_UNSUPPORTED)
    return statPathLegacy(path, statbuf);
  if (result < 0)
    return -1;
  return statPathLegacy(alias, statbuf);
}

int statPath(const char *path, struct stat *statbuf) {
  // The current-directory entry needs no LFN lookup. Some providers reject
  // "." in the LFN attribute call even when DOS can resolve it directly.
  if (path && path[0] == '.' && path[1] == '\0')
    return statPathLegacy(path, statbuf);

  uint8_t path_attributes = 0;
  const int attribute_result = getLFNAttributes(path, path_attributes);
  if (attribute_result == DOS_LFN_UNSUPPORTED)
    return statPathViaAlias(path, statbuf);
  if (attribute_result < 0)
    return -1;
  if (isRootPath(path)) {
    initializeStat(statbuf, path_attributes | 0x10, false, 0, {});
    return 0;
  }

  if (copyPathAt(path, 0, DOS_LFN_FIND_DATA_OFFSET) < 0)
    return -1;

  DosLFNFindData result_buffer{};
  copyToTransfer(&result_buffer, sizeof(result_buffer),
                 DOS_LFN_FIND_DATA_OFFSET);
  RealModeRegisters search{};
  search.eax = 0x714e;
  search.ecx = 0x37; // Read-only, hidden, system, directory, and archive.
  search.ds = __llvm_libc_dos_transfer_segment;
  search.edx = 0;
  search.es = __llvm_libc_dos_transfer_segment;
  search.edi = DOS_LFN_FIND_DATA_OFFSET;
  search.esi = 1; // Return DOS date/time values in the find-data record.
  const int search_result = callDOSLFN(search);
  if (search_result == DOS_LFN_UNSUPPORTED)
    return statPathViaAlias(path, statbuf);
  if (search_result < 0)
    return fail(-search_result);

  DosLFNFindData entry{};
  copyFromTransfer(&entry, sizeof(entry), DOS_LFN_FIND_DATA_OFFSET);
  RealModeRegisters close{};
  close.eax = 0x71a1;
  close.ebx = static_cast<uint16_t>(search.eax);
  const int close_result = callDOSLFN(close);
  if (close_result == DOS_LFN_UNSUPPORTED)
    return fail(EIO);
  if (close_result < 0)
    return fail(-close_result);

  const uint64_t file_size = (static_cast<uint64_t>(entry.size_high) << 32) |
                             entry.size_low;
  if (file_size >
      static_cast<uint64_t>(cpp::numeric_limits<off_t>::max()))
    return fail(ERANGE);
  const uint32_t dos_time = static_cast<uint32_t>(entry.modification_time);
  initializeStat(statbuf, path_attributes, false,
                 static_cast<off_t>(file_size),
                 dosDateTime(static_cast<uint16_t>(dos_time >> 16),
                             static_cast<uint16_t>(dos_time)));
  return 0;
}

bool verifyRegularPathIdentity(const char *path, uint64_t identity,
                               struct stat &path_status) {
  if (!path || !path[0] || !identity)
    return false;
  const int saved_errno = libc_errno;
  const int stat_result = statPath(path, &path_status);
  if (stat_result < 0) {
    libc_errno = saved_errno;
    return false;
  }
  const bool valid =
      S_ISREG(path_status.st_mode) && pathIdentity(path) == identity;
  libc_errno = saved_errno;
  return valid;
}

bool verifyTrackedHandlePath(int fd, struct stat &path_status) {
  const unsigned index = static_cast<unsigned>(fd);
  return index < DOS_MAX_TRACKED_HANDLES && DOSHandlePathValid[index] &&
         DOSHandlePathSafe[index] &&
         verifyRegularPathIdentity(DOSHandlePaths[index],
                                   DOSHandlePathIdentity[index], path_status);
}

int setReadOnlyForPath(const char *path, bool read_only) {
  const int result = setDOSReadOnly(path, read_only, true);
  if (result != DOS_LFN_UNSUPPORTED)
    return result;

  char alias[DOS_TRUENAME_SIZE];
  const int converted = shortName(path, alias, sizeof(alias));
  if (converted == DOS_LFN_UNSUPPORTED)
    return setDOSReadOnly(path, read_only, false);
  if (converted < 0)
    return -1;
  return setDOSReadOnly(alias, read_only, false);
}

int reapplyHandleFchmodTarget(const char *path, uint64_t identity,
                              uint8_t target) {
  if (target == DOS_FCHMOD_TARGET_NONE)
    return 0;
  if (target != DOS_FCHMOD_TARGET_WRITABLE &&
      target != DOS_FCHMOD_TARGET_READ_ONLY)
    return fail(ENOTSUP);

  struct stat path_status{};
  if (!verifyRegularPathIdentity(path, identity, path_status))
    return fail(ENOTSUP);
  const bool read_only = target == DOS_FCHMOD_TARGET_READ_ONLY;
  if (setReadOnlyForPath(path, read_only) < 0)
    return -1;
  if (!verifyRegularPathIdentity(path, identity, path_status))
    return fail(ENOTSUP);
  if (((path_status.st_mode & 0222) == 0) != read_only)
    return fail(EIO);
  return 0;
}

} // namespace

// Public DOS32 bridge; all addresses are bounded to the first megabyte.
extern "C" int dos32_rm_interrupt(unsigned vector, dos32_rm_regs *regs) {
  if (vector > 255 || !regs || regs->reserved || regs->ss || regs->sp)
    return fail(EINVAL);
  dos32_rm_regs frame = *regs;
  auto *ptr = &frame;
  unsigned function = 0x300;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(function), "+D"(ptr)
               : "b"(vector), "c"(0)
               : "cc", "memory");
  if (failed)
    return fail(EIO);
  *regs = frame;
  return 0;
}

extern "C" int dos32_dos_alloc(size_t bytes, dos32_dos_memory *block) {
  if (!block || !bytes || bytes > 0xffff0)
    return fail(EINVAL);
  unsigned ax = 0x100, bx = (bytes + 15) / 16, dx;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(ax), "+b"(bx), "=d"(dx)
               :
               : "cc", "memory");
  if (failed)
    return fail(ENOMEM);
  block->segment = ax;
  block->selector = dx;
  return 0;
}

extern "C" int dos32_dos_free(dos32_dos_memory *block) {
  if (!block || !block->selector)
    return fail(EINVAL);
  unsigned ax = 0x101, dx = block->selector;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(ax), "+d"(dx)
               :
               : "cc", "memory");
  if (failed)
    return fail(EIO);
  block->segment = block->selector = 0;
  return 0;
}

static int conventionalCopy(uint32_t address, void *buffer, size_t size,
                            bool write) {
  if (address > 0x100000 || size > 0x100000 - address || (!buffer && size))
    return fail(EINVAL);
  if (!size)
    return 0;
  TemporaryDosMemorySelector selector;
  int result = selector.create(address, size - 1);
  if (result < 0)
    return fail(-result);
  if (write)
    copyToDosSelector(selector.get(), 0, buffer, size);
  else
    copyFromDosSelector(selector.get(), 0, buffer, size);
  result = selector.release();
  return result < 0 ? fail(-result) : 0;
}
extern "C" int dos32_conventional_read(void *dst, uint32_t address,
                                       size_t size) {
  return conventionalCopy(address, dst, size, false);
}
extern "C" int dos32_conventional_write(uint32_t address, const void *src,
                                        size_t size) {
  return conventionalCopy(address, const_cast<void *>(src), size, true);
}
extern "C" uint8_t dos32_in8(uint16_t port) {
  uint8_t value;
  asm volatile("inb %w1, %0" : "=a"(value) : "d"(port) : "memory");
  return value;
}
extern "C" void dos32_out8(uint16_t port, uint8_t value) {
  asm volatile("outb %0, %w1" : : "a"(value), "d"(port) : "memory");
}

int dos::setHandleReadOnly(int fd, bool read_only) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (dos::isPipeDescriptor(fd))
    return fail(ENOTSUP);

  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return fail(-info);
  if (info & DOS_CHARACTER_DEVICE)
    return fail(ENOTSUP);

  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return fail(ENOTSUP);
  struct stat path_status{};
  if (!verifyTrackedHandlePath(fd, path_status))
    return fail(ENOTSUP);

  const int result = setReadOnlyForPath(DOSHandlePaths[index], read_only);
  if (result < 0)
    return result == DOS_LFN_UNSUPPORTED ? fail(ENOTSUP) : -1;
  if (!verifyTrackedHandlePath(fd, path_status))
    return fail(ENOTSUP);
  if (((path_status.st_mode & 0222) == 0) != read_only)
    return fail(EIO);

  setHandleFchmodTarget(fd, read_only ? DOS_FCHMOD_TARGET_READ_ONLY
                                      : DOS_FCHMOD_TARGET_WRITABLE);
  return 0;
}

mode_t dos::setUmask(mode_t mask) {
  const mode_t previous = DOSUmask;
  DOSUmask = mask & 0777;
  return previous;
}

mode_t dos::applyUmask(mode_t mode) { return mode & ~DOSUmask & 0777; }

extern "C" int __llvm_libc_dos_exec_wait(const char *path,
                                         const char *command_tail) {
  ExecTransfer transfer{};
  char short_path[DOS_TRUENAME_SIZE];
  const char *executable_path = path;
  const int saved_errno = libc_errno;
  const int short_result = shortName(path, short_path, sizeof(short_path));
  if (short_result == 0)
    executable_path = short_path;
  else if (short_result == DOS_LFN_UNSUPPORTED || short_result == -ENOENT)
    libc_errno = saved_errno;
  else
    return -1;

  size_t path_length = 0;
  for (; executable_path[path_length]; ++path_length) {
    if (path_length == sizeof(transfer.path) - 1)
      return fail(EINVAL);
    transfer.path[path_length] = executable_path[path_length];
  }
  if (!path_length)
    return fail(ENOENT);

  size_t tail_length = 0;
  for (; command_tail[tail_length]; ++tail_length) {
    if (tail_length == sizeof(transfer.tail) - 2 ||
        command_tail[tail_length] == '\r')
      return fail(E2BIG);
    transfer.tail[tail_length + 1] = command_tail[tail_length];
  }
  transfer.tail[0] = static_cast<char>(tail_length);
  transfer.tail[tail_length + 1] = '\r';

  const uint16_t segment = __llvm_libc_dos_transfer_segment;
  // DPMI replaced the PSP's environment segment with a protected-mode
  // selector. Real-mode DOS EXEC needs the original segment.
  transfer.parameters.environment = __llvm_libc_dos_environment_segment;
  transfer.parameters.tail = {offsetof(ExecTransfer, tail), segment};
  transfer.parameters.first_fcb = {offsetof(ExecTransfer, first_fcb), segment};
  transfer.parameters.second_fcb = {offsetof(ExecTransfer, second_fcb),
                                    segment};
  copyToTransfer(&transfer, offsetof(ExecTransfer, path) + path_length + 1);

  RealModeRegisters exec{};
  exec.eax = 0x4b00;
  exec.edx = offsetof(ExecTransfer, path);
  exec.ds = segment;
  exec.es = segment;
  CloexecJFTFilter cloexec_filter;
  const int filter_result = cloexec_filter.excludeMarkedHandles();
  if (filter_result < 0)
    return fail(-filter_result);
  const int result = callDOS(exec);
  const int restore_result = cloexec_filter.restore();
  if (restore_result < 0)
    return fail(-restore_result);
  if (result < 0)
    return fail(-result);
  invalidateHandlePathsForExec();

  RealModeRegisters status{};
  status.eax = 0x4d00;
  const int child = callDOS(status);
  return child < 0 ? fail(-child) : child;
}

extern "C" int __llvm_libc_dos_get_psp() {
  RealModeRegisters registers{};
  registers.eax = 0x6200;
  const int result = callDOS(registers);
  return result < 0 ? fail(-result)
                    : static_cast<int>(registers.ebx & 0xffff);
}

int getDOSPathAttributes(const char *path, unsigned &attributes,
                         bool *lfn_out = nullptr) {
  if (copyPath(path) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.eax = 0x7143;
  registers.ebx = 0;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  int result = callDOSLFN(registers);
  const bool lfn = result != DOS_LFN_UNSUPPORTED;
  if (!lfn) {
    registers = {};
    registers.eax = 0x4300;
    registers.ds = __llvm_libc_dos_transfer_segment;
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);

  attributes = registers.ecx;
  if (lfn_out)
    *lfn_out = lfn;
  return 0;
}

int removeDOSDirectory(const char *path) {
  if (copyPath(path) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.eax = 0x713a;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.eax = 0x3a00;
    registers.ds = __llvm_libc_dos_transfer_segment;
    result = callDOS(registers);
  }
  return result < 0 ? fail(-result) : 0;
}

extern "C" int __llvm_libc_dos_true_name(const char *path, char *result,
                                          size_t result_size) {
  return trueName(path, result, result_size);
}

extern "C" uint64_t __llvm_libc_dos_path_identity(const char *path) {
  return pathIdentity(path);
}

extern "C" uint64_t __llvm_libc_dos_get_path_identity(int fd) {
  if (static_cast<unsigned>(fd) >= DOS_MAX_TRACKED_HANDLES)
    return 0;
  return DOSHandlePathIdentity[fd];
}

extern "C" int __llvm_libc_dos_set_readonly(const char *path, int read_only) {
  return setReadOnlyForPath(path, read_only != 0);
}

extern "C" int __llvm_libc_dos_mkdir(const char *path, mode_t mode) {
  if (copyPath(path) < 0)
    return -1;
  RealModeRegisters registers{};
  registers.eax = 0x7139;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.eax = 0x3900;
    registers.ds = __llvm_libc_dos_transfer_segment;
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);
  if ((mode & 0222) == 0 && setReadOnlyForPath(path, true) < 0)
    return -1;
  return 0;
}

extern "C" int __llvm_libc_dos_chdir(const char *path) {
  if (copyPath(path) < 0)
    return -1;
  RealModeRegisters registers{};
  registers.eax = 0x713b;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.eax = 0x3b00;
    registers.ds = __llvm_libc_dos_transfer_segment;
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);

  unsigned char drive_letter = static_cast<unsigned char>(path[0]);
  if (path[0] && path[1] == ':') {
    if (drive_letter >= 'a' && drive_letter <= 'z')
      drive_letter = static_cast<unsigned char>(drive_letter - 'a' + 'A');
    if (drive_letter >= 'A' && drive_letter <= 'Z') {
      const unsigned requested_drive = drive_letter - 'A';
      RealModeRegisters select_drive{};
      select_drive.eax = 0x0e00;
      select_drive.edx = requested_drive;
      const int select_result = callDOS(select_drive);
      if (select_result < 0)
        return fail(-select_result);

      RealModeRegisters current_drive{};
      current_drive.eax = 0x1900;
      const int current_result = callDOS(current_drive);
      if (current_result < 0)
        return fail(-current_result);
      if ((current_drive.eax & 0xff) != requested_drive)
        return fail(ENODEV);
    }
  }
  return 0;
}

extern "C" int __llvm_libc_dos_rmdir(const char *path) {
  return removeDOSDirectory(path);
}

extern "C" bool __llvm_libc_timespec_get_utc(struct timespec *);
int utime(const char *, const struct utimbuf *);

LLVM_LIBC_FUNCTION(int, utime, (const char *path, const struct utimbuf *times)) {
  if (!path)
    return fail(EINVAL);
  time_t modified;
  if (times) {
    if (times->actime / 2 != times->modtime / 2)
      return fail(ENOTSUP);
    modified = times->modtime;
  } else {
    struct timespec now{};
    if (!__llvm_libc_timespec_get_utc(&now))
      return fail(EIO);
    modified = now.tv_sec;
  }
  struct tm calendar{};
  if (!time_utils::update_from_seconds(modified, &calendar) ||
      calendar.tm_year < 80 || calendar.tm_year > 207)
    return fail(EOVERFLOW);
  int fd = open(path, O_RDONLY);
  if (fd < 0)
    return -1;
  int info = handleDeviceInfo(fd);
  int result;
  if (info < 0) {
    result = fail(-info);
  } else if (info & DOS_CHARACTER_DEVICE) {
    result = fail(ENOTSUP);
  } else {
    RealModeRegisters registers{};
    registers.eax = 0x5701;
    registers.ebx = fd;
    registers.ecx = (calendar.tm_hour << 11) | (calendar.tm_min << 5) |
                    (calendar.tm_sec / 2);
    registers.edx = ((calendar.tm_year - 80) << 9) |
                    ((calendar.tm_mon + 1) << 5) | calendar.tm_mday;
    int status = callDOS(registers);
    result = status < 0 ? fail(-status) : 0;
  }
  int saved_errno = libc_errno;
  int close_result = close(fd);
  if (result < 0) {
    libc_errno = saved_errno;
    return -1;
  }
  return close_result;
}

extern "C" int __llvm_libc_dos_rename(const char *from, const char *to) {
  char canonical_from[DOS_TRUENAME_SIZE];
  char canonical_to[DOS_TRUENAME_SIZE];
  const int saved_errno = libc_errno;
  const uint64_t from_identity = pathIdentity(from);
  const bool have_canonical_from =
      fchmodCanonicalPath(from, canonical_from, sizeof(canonical_from)) == 0;
  libc_errno = saved_errno;
  size_t from_length = 0;
  if (copyPathAt(from, 0, DOS_DTA_OFFSET, &from_length) < 0)
    return -1;
  const size_t to_offset = from_length + 1;
  if (copyPathAt(to, to_offset, DOS_DTA_OFFSET - to_offset) < 0)
    return -1;
  RealModeRegisters registers{};
  registers.eax = 0x7156;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  registers.es = __llvm_libc_dos_transfer_segment;
  registers.edi = to_offset;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.eax = 0x5600;
    registers.ds = __llvm_libc_dos_transfer_segment;
    registers.edx = 0;
    registers.es = __llvm_libc_dos_transfer_segment;
    registers.edi = to_offset;
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);
  const bool have_canonical_to =
      fchmodCanonicalPath(to, canonical_to, sizeof(canonical_to)) == 0;
  const uint64_t to_identity = pathIdentity(to);
  if (have_canonical_from && have_canonical_to) {
    updateHandlePathsForRename(canonical_from, canonical_to, from_identity,
                               to_identity);
  } else {
    for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index) {
      if (DOSHandlePathIdentity[index] != from_identity)
        continue;
      DOSHandlePathIdentity[index] = to_identity;
      DOSHandlePathValid[index] = false;
      DOSHandlePathSafe[index] = false;
    }
  }
  libc_errno = saved_errno;
  return 0;
}

LLVM_LIBC_FUNCTION(int, rename, (const char *from, const char *to)) {
  if (!from || !to)
    return fail(EINVAL);
  size_t index = 0;
  while (from[index] && from[index] == to[index])
    ++index;
  if (from[index] == to[index]) {
    struct stat status{};
    return statPath(from, &status);
  }
  return __llvm_libc_dos_rename(from, to);
}

// The opaque state is a DOS Disk Transfer Area. FindNext requires the DTA
// state from its preceding call, so each LLVM directory iterator keeps its
// own copy and installs it only for the duration of the DOS call.
extern "C" int __llvm_libc_dos_find_first(const char *pattern, void *state,
                                           char *name,
                                           unsigned *attributes) {
  if (!state || !name || !attributes)
    return fail(EINVAL);
  bool dos_error = false;
  unsigned dos_error_code = 0;
  const int result = legacyFindOperation(true, pattern, state, name,
                                         attributes, nullptr, nullptr, nullptr,
                                         dos_error, dos_error_code);
  if (result < 0) {
    if (dos_error && result == -ENOENT)
      return 1;
    return dos_error ? fail(-result) : -1;
  }
  return 0;
}

extern "C" int __llvm_libc_dos_find_next(void *state, char *name,
                                          unsigned *attributes) {
  if (!state || !name || !attributes)
    return fail(EINVAL);
  bool dos_error = false;
  unsigned dos_error_code = 0;
  const int result = legacyFindOperation(false, nullptr, state, name,
                                         attributes, nullptr, nullptr, nullptr,
                                         dos_error, dos_error_code);
  if (result < 0) {
    if (dos_error && result == -ENOENT)
      return 1;
    return dos_error ? fail(-result) : -1;
  }
  return 0;
}

extern "C" int __llvm_libc_dos_find_first_ex(
    const char *pattern, void *opaque_state, size_t state_size, char *name,
    size_t name_size, unsigned *attributes, uint32_t *size, uint16_t *date,
    uint16_t *time) {
  if (!opaque_state || state_size < dos::DOS_LFN_FIND_STATE_SIZE || !name ||
      name_size < dos::DOS_LFN_FIND_NAME_SIZE || !attributes)
    return fail(EINVAL);

  auto &state = *static_cast<DOSFindState *>(opaque_state);
  if (state.signature == DOS_FIND_STATE_SIGNATURE) {
    const int close_error = closeFindState(state);
    if (close_error)
      return fail(close_error);
  }
  resetFindState(state);
  state.signature = DOS_FIND_STATE_SIGNATURE;

  if (copyPathAt(pattern, 0, DOS_LFN_FIND_DATA_OFFSET, nullptr,
                 /*AllowWildcards=*/true) < 0)
    return -1;

  DosLFNFindData result_buffer{};
  copyToTransfer(&result_buffer, sizeof(result_buffer),
                 DOS_LFN_FIND_DATA_OFFSET);
  RealModeRegisters search{};
  search.eax = 0x714e;
  search.ecx = 0x37; // Read-only, hidden, system, directory, and archive.
  search.ds = __llvm_libc_dos_transfer_segment;
  search.edx = 0;
  search.es = __llvm_libc_dos_transfer_segment;
  search.edi = DOS_LFN_FIND_DATA_OFFSET;
  search.esi = 1; // Return DOS date/time values in the find-data record.
  bool dos_called = false;
  const int search_result = callDOSLFN(search, &dos_called);
  if (search_result == DOS_LFN_UNSUPPORTED) {
    resetFindState(state);
    state.signature = DOS_FIND_STATE_SIGNATURE;
    return legacyFindFirst(pattern, state, name, attributes, size, date,
                           time);
  }
  if (search_result < 0) {
    if (dos_called && (search.flags & 1) &&
        (search.eax & 0xffff) == 18)
      return 1;
    return fail(-search_result);
  }

  state.mode = DOSFindMode::LFN;
  state.lfn_handle = static_cast<uint16_t>(search.eax);
  state.active = 1;
  if (copyLFNFindEntry(name, name_size, attributes, size, date, time) < 0) {
    closeFindState(state);
    return -1;
  }
  return 0;
}

extern "C" int __llvm_libc_dos_find_next_ex(
    void *opaque_state, size_t state_size, char *name, size_t name_size,
    unsigned *attributes, uint32_t *size, uint16_t *date, uint16_t *time) {
  if (!opaque_state || state_size < dos::DOS_LFN_FIND_STATE_SIZE || !name ||
      name_size < dos::DOS_LFN_FIND_NAME_SIZE || !attributes)
    return fail(EINVAL);

  auto &state = *static_cast<DOSFindState *>(opaque_state);
  if (state.signature != DOS_FIND_STATE_SIGNATURE)
    return fail(EINVAL);
  if (!state.active)
    return 1;

  if (state.mode == DOSFindMode::Legacy) {
    const int result =
        legacyFindNext(state, name, attributes, size, date, time);
    if (result < 0)
      closeFindState(state);
    return result;
  }
  if (state.mode != DOSFindMode::LFN)
    return fail(EINVAL);

  DosLFNFindData result_buffer{};
  copyToTransfer(&result_buffer, sizeof(result_buffer),
                 DOS_LFN_FIND_DATA_OFFSET);
  RealModeRegisters search{};
  search.eax = 0x714f;
  search.ebx = state.lfn_handle;
  search.es = __llvm_libc_dos_transfer_segment;
  search.edi = DOS_LFN_FIND_DATA_OFFSET;
  search.esi = 1; // Return DOS date/time values in the find-data record.
  bool dos_called = false;
  const int search_result = callDOSLFN(search, &dos_called);
  if (search_result == DOS_LFN_UNSUPPORTED) {
    closeFindState(state);
    return fail(EIO);
  }
  if (search_result < 0) {
    const bool at_end = dos_called && (search.flags & 1) &&
                        (search.eax & 0xffff) == 18;
    const int close_error = closeFindState(state);
    if (at_end)
      return close_error ? fail(close_error) : 1;
    return fail(-search_result);
  }

  if (copyLFNFindEntry(name, name_size, attributes, size, date, time) < 0) {
    closeFindState(state);
    return -1;
  }
  return 0;
}

extern "C" int __llvm_libc_dos_find_close_ex(void *opaque_state,
                                              size_t state_size) {
  if (!opaque_state || state_size < dos::DOS_LFN_FIND_STATE_SIZE)
    return fail(EINVAL);
  auto &state = *static_cast<DOSFindState *>(opaque_state);
  if (state.signature != DOS_FIND_STATE_SIGNATURE)
    return 0;
  const int close_error = closeFindState(state);
  return close_error ? fail(close_error) : 0;
}

ssize_t dos::writeHandle(unsigned handle, const char *buffer, size_t size) {
  copyToTransfer(buffer, size);
  RealModeRegisters registers{};
  registers.eax = 0x4000;
  registers.ebx = handle;
  registers.ecx = size;
  registers.ds = __llvm_libc_dos_transfer_segment;
  return callDOS(registers);
}

int flushPendingWriteLF(int fd, bool cursor_at_eof = false) {
  const unsigned index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return 0;

  auto &buffer = readBuffer(fd);
  if (!buffer.pending_write_lf)
    return 0;

  const unsigned origin = buffer.pending_write_fd;
  if (buffer.pending_write_append && !cursor_at_eof) {
    uint32_t position;
    const int result = seekDOSHandle(fd, SEEK_END, 0, position);
    if (result < 0)
      return fail(-result);
    resetHandleReadStateGroup(fd);
  }
  const auto written = dos::writeHandle(fd, "\n", 1);
  if (written < 0)
    return fail(-written);
  if (written != 1)
    return fail(ENOSPC);

  buffer.pending_write_lf = false;
  buffer.pending_write_append = false;
  if (origin < DOS_MAX_TRACKED_HANDLES && origin != index)
    DOSHandlePendingLFRetryCredit[origin] = true;
  return 0;
}

bool dos::descriptorModeIsSet(int fd) {
  const auto index = static_cast<unsigned>(fd);
  return index < DOS_MAX_TRACKED_HANDLES &&
         DOSHandleModeInitialized[index];
}

int dos::getDescriptorFlags(int fd, int &flags) {
  if (!validHandle(fd))
    return -EBADF;
  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return info;
  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return -EBADF;
  flags = DOSHandleDescriptorFlags[index];
  return 0;
}

int dos::setDescriptorFlags(int fd, int flags) {
  if ((flags & ~FD_CLOEXEC) != 0)
    return -EINVAL;
  int current = 0;
  const int result = getDescriptorFlags(fd, current);
  if (result < 0)
    return result;
  DOSHandleDescriptorFlags[fd] = flags;
  return 0;
}

int dos::openPipeReservation(int access) {
  // The runtime uses the handle number, while the actual pipe lives in
  // process memory. DOS EXEC must not inherit the backing NUL handle.
  constexpr char device[] = "NUL";
  copyToTransfer(device, sizeof(device));
  RealModeRegisters registers{};
  registers.eax = 0x3d80 | access;
  registers.ds = __llvm_libc_dos_transfer_segment;
  const int result = callDOS(registers);
  if (result >= 0 && static_cast<unsigned>(result) < DOS_MAX_TRACKED_HANDLES) {
    closePipeDescriptor(result);
    forgetHandleMetadata(result);
  }
  return result;
}

int dos::getHandleStatusFlags(int fd, int &flags) {
  if (!validHandle(fd))
    return -EBADF;
  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return info;
  const int pipe_result = getPipeStatusFlags(fd, flags);
  if (pipe_result != 0)
    return pipe_result > 0 ? 0 : pipe_result;

  const auto index = static_cast<unsigned>(fd);
  if (index >= DOS_MAX_TRACKED_HANDLES)
    return -EBADF;
  int access = O_RDWR;
  if (DOSHandleAccessFlagsInitialized[index])
    access = DOSHandleAccessFlags[index];
  else if (index == 0)
    access = O_RDONLY;
  else if (index == 1 || index == 2)
    access = O_WRONLY;
  flags = access | previousHandleMode(fd);
  if (DOSHandleAppend[index])
    flags |= O_APPEND;
  if (DOSHandleNonblock[index])
    flags |= O_NONBLOCK;
  return 0;
}

int dos::setHandleStatusFlags(int fd, int flags) {
  int current = 0;
  const int result = getHandleStatusFlags(fd, current);
  if (result < 0)
    return result;
  const int pipe_result = setPipeStatusFlags(fd, flags);
  if (pipe_result != 0)
    return pipe_result > 0 ? 0 : pipe_result;

  constexpr int SUPPORTED_FLAGS = O_ACCMODE | O_APPEND | O_NONBLOCK |
                                  O_TEXT | O_BINARY;
  if ((flags & ~SUPPORTED_FLAGS) != 0 ||
      (flags & O_ACCMODE) != (current & O_ACCMODE) ||
      (flags & (O_TEXT | O_BINARY)) != (current & (O_TEXT | O_BINARY)))
    return -EINVAL;
  if ((flags & O_APPEND) != (current & O_APPEND))
    return -ENOTSUP;
  if ((flags & O_NONBLOCK) != (current & O_NONBLOCK)) {
    const int info = handleDeviceInfo(fd);
    if (info < 0)
      return info;
    // Disk files are always ready. The DOS character-device API has no
    // nonblocking mode here, so do not claim one for those handles.
    if (info & DOS_CHARACTER_DEVICE)
      return -ENOTSUP;
    const unsigned owner = readBufferOwner(fd);
    for (unsigned index = 0; index < DOS_MAX_TRACKED_HANDLES; ++index)
      if (DOSHandleReadBufferInitialized[index] &&
          DOSHandleReadBufferOwners[index] == owner)
        DOSHandleNonblock[index] = (flags & O_NONBLOCK) != 0;
  }
  // Regular DOS files are always ready, so O_NONBLOCK is an observable status
  // flag with no I/O effect. Character-device changes remain unsupported.
  return 0;
}

int dos::queryHandleReadiness(int fd, bool want_read, bool want_write,
                              bool &read_ready, bool &write_ready,
                              bool *hangup, bool *error) {
  read_ready = false;
  write_ready = false;
  if (hangup)
    *hangup = false;
  if (error)
    *error = false;

  bool pipe_hangup = false;
  bool pipe_error = false;
  const int pipe_result = queryPipeReadiness(fd, want_read, want_write,
                                             read_ready, write_ready,
                                             pipe_hangup, pipe_error);
  if (pipe_result != 0) {
    if (pipe_result < 0)
      return pipe_result;
    if (hangup)
      *hangup = pipe_hangup;
    if (error)
      *error = pipe_error;
    return 0;
  }
  if (!validHandle(fd))
    return -EBADF;

  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return info;

  // DOS reports error 1 when the network redirector is not loaded. In that
  // case handles are local; when a redirector is present, AH=44h/AL=0Ah
  // distinguishes remote handles, whose readiness DOS cannot report safely.
  const int remote = handleRemoteInfo(fd);
  if (remote < 0 && remote != -EINVAL)
    return remote;
  if (remote > 0)
    return -ENOTSUP;

  if (!(info & DOS_CHARACTER_DEVICE)) {
    // DOS disk-file status calls report EOF as not-ready, but POSIX select
    // treats EOF as readable. Local disk-file reads and writes complete
    // synchronously, so both directions are ready even at EOF.
    read_ready = want_read;
    write_ready = want_write;
    return 0;
  }

  if (info & DOS_NULL_DEVICE) {
    // Reads from NUL return EOF without blocking; writes complete immediately.
    read_ready = want_read;
    write_ready = want_write;
    return 0;
  }

  if (want_read) {
    read_ready = bufferedReadCanComplete(fd);
    if (!read_ready) {
      const int status = handleReadiness(fd, 6);
      if (status < 0)
        return status;
      read_ready = status != 0;
    }
  }

  if (want_write) {
    const int status = handleReadiness(fd, 7);
    if (status < 0)
      return status;
    write_ready = status != 0;
  }
  return 0;
}

LLVM_LIBC_FUNCTION(int, open, (const char *path, int flags, ...)) {
  const unsigned access = flags & O_ACCMODE;
  const unsigned file_mode = flags & (O_BINARY | O_TEXT);
  mode_t creation_mode = 0;
  if (flags & O_CREAT) {
    va_list args;
    va_start(args, flags);
    creation_mode = dos::applyUmask(va_arg(args, mode_t));
    va_end(args);
  }
  if (access > O_RDWR ||
      (flags & ~(O_ACCMODE | O_CREAT | O_EXCL | O_TRUNC | O_APPEND |
                 O_BINARY | O_TEXT | O_CLOEXEC | O_NONBLOCK)) ||
      file_mode == (O_BINARY | O_TEXT) ||
      ((flags & O_TRUNC) && access == O_RDONLY))
    return fail(EINVAL);

  if (copyPath(path) < 0)
    return -1;

  unsigned action = 0;
  if ((flags & (O_CREAT | O_EXCL)) != (O_CREAT | O_EXCL))
    action = (flags & O_TRUNC) ? 2 : 1;
  if (flags & O_CREAT)
    action |= 0x10;
  // DOS can represent only a single read-only attribute. Apply the creation
  // mask when it removes every write bit; other POSIX permission distinctions
  // cannot be represented by the DOS filesystem.
  const unsigned creation_attributes =
      (flags & O_CREAT) && (creation_mode & 0222) == 0 ? 0x01 : 0;

  RealModeRegisters registers{};
  registers.eax = 0x716c;
  registers.ebx = access;
  registers.ecx = creation_attributes;
  registers.edx = action;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.esi = 0;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.ds = __llvm_libc_dos_transfer_segment;
    if (flags & (O_CREAT | O_TRUNC)) {
      // DOS 4+ extended open. The low nibble controls existing files,
      // and bit 4 permits creating a missing file.
      registers.eax = 0x6c00;
      registers.ebx = access;
      registers.ecx = creation_attributes;
      registers.edx = action;
    } else {
      registers.eax = 0x3d00 | access;
    }
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);
  if (static_cast<unsigned>(result) >= DOS_MAX_TRACKED_HANDLES) {
    RealModeRegisters close_registers{};
    close_registers.eax = 0x3e00;
    close_registers.ebx = result;
    callDOS(close_registers);
    return fail(EMFILE);
  }
  if (flags & O_NONBLOCK) {
    const int info = handleDeviceInfo(result);
    if (info < 0 || (info & DOS_CHARACTER_DEVICE)) {
      RealModeRegisters close_registers{};
      close_registers.eax = 0x3e00;
      close_registers.ebx = result;
      callDOS(close_registers);
      return fail(info < 0 ? -info : ENOTSUP);
    }
  }
  dos::closePipeDescriptor(result);
  DOSHandlePathIdentity[result] = pathIdentity(path);
  setHandlePath(result, path);
  inheritHandleFchmodTarget(result);
  DOSHandleAppend[result] = false;
  DOSHandleAccessFlags[result] = access;
  DOSHandleAccessFlagsInitialized[result] = true;
  DOSHandleDescriptorFlags[result] = flags & O_CLOEXEC ? FD_CLOEXEC : 0;
  resetHandleMode(result, file_mode == O_TEXT ? O_TEXT : O_BINARY);
  DOSHandleNonblock[result] = (flags & O_NONBLOCK) != 0;
  if ((flags & O_APPEND) && access != O_RDONLY) {
    const int info = handleDeviceInfo(result);
    DOSHandleAppend[result] = info < 0 || !(info & DOS_CHARACTER_DEVICE);
  }
  return result;
}

LLVM_LIBC_FUNCTION(int, close, (int fd)) {
  if (!validHandle(fd))
    return fail(EBADF);

  const unsigned index = static_cast<unsigned>(fd);
  char path[dos::DOS_LFN_FIND_NAME_SIZE] = {};
  uint64_t identity = 0;
  uint8_t target = DOS_FCHMOD_TARGET_NONE;
  bool path_safe = false;
  if (index < DOS_MAX_TRACKED_HANDLES) {
    identity = DOSHandlePathIdentity[index];
    target = DOSHandleFchmodTargets[index];
    path_safe = DOSHandlePathValid[index] && DOSHandlePathSafe[index];
    for (size_t character = 0; character < sizeof(path); ++character) {
      path[character] = DOSHandlePaths[index][character];
      if (!path[character])
        break;
    }
  }

  RealModeRegisters registers{};
  registers.eax = 0x3e00;
  registers.ebx = fd;
  const int result = callDOS(registers);
  if (result < 0)
    return fail(-result);
  if (index < DOS_MAX_TRACKED_HANDLES) {
    dos::closePipeDescriptor(fd);
    forgetHandleMetadata(fd);
  }

  if (target == DOS_FCHMOD_TARGET_NONE)
    return 0;
  // DOS has already closed fd. Report failed reapplication even though that
  // close cannot be rolled back; never report a durable mode we could not set.
  if (!path_safe)
    return fail(ENOTSUP);
  return reapplyHandleFchmodTarget(path, identity, target);
}

LLVM_LIBC_FUNCTION(int, dup, (int fd)) {
  if (!validHandle(fd))
    return fail(EBADF);

  RealModeRegisters registers{};
  registers.eax = 0x4500;
  registers.ebx = fd;
  const int result = callDOS(registers);
  if (result < 0)
    return fail(-result);

  if (dos::isPipeDescriptor(fd) &&
      static_cast<unsigned>(result) >= DOS_MAX_TRACKED_HANDLES) {
    RealModeRegisters close_registers{};
    close_registers.eax = 0x3e00;
    close_registers.ebx = result;
    callDOS(close_registers);
    return fail(EMFILE);
  }

  dos::duplicatePipeDescriptor(fd, result);
  duplicateHandleMetadata(fd, result);
  return result;
}

LLVM_LIBC_FUNCTION(int, dup2, (int oldfd, int newfd)) {
  if (!validHandle(oldfd))
    return fail(EBADF);
  if (!validHandle(newfd))
    return fail(EBADF);

  const int source_info = handleDeviceInfo(oldfd);
  if (source_info < 0)
    return fail(-source_info);
  if (oldfd == newfd)
    return newfd;

  // DOS AH=46h closes newfd before it validates oldfd. Check oldfd first so
  // an invalid source cannot close an otherwise open destination.
  const unsigned destination_index = static_cast<unsigned>(newfd);
  if (dos::isPipeDescriptor(oldfd) &&
      destination_index >= DOS_MAX_TRACKED_HANDLES)
    return fail(EBADF);

  char destination_path[dos::DOS_LFN_FIND_NAME_SIZE] = {};
  uint64_t destination_identity = 0;
  uint8_t destination_target = DOS_FCHMOD_TARGET_NONE;
  bool destination_path_safe = false;
  if (destination_index < DOS_MAX_TRACKED_HANDLES) {
    destination_identity = DOSHandlePathIdentity[destination_index];
    destination_target = DOSHandleFchmodTargets[destination_index];
    destination_path_safe = DOSHandlePathValid[destination_index] &&
                            DOSHandlePathSafe[destination_index];
    for (size_t character = 0; character < sizeof(destination_path);
         ++character) {
      destination_path[character] =
          DOSHandlePaths[destination_index][character];
      if (!destination_path[character])
        break;
    }
  }

  RealModeRegisters registers{};
  registers.eax = 0x4600;
  registers.ebx = oldfd;
  registers.ecx = newfd;
  const int result = callDOS(registers);
  if (result < 0)
    return fail(-result);

  if (destination_index < DOS_MAX_TRACKED_HANDLES) {
    dos::duplicatePipeDescriptor(oldfd, newfd);
    forgetHandleMetadata(newfd);
    duplicateHandleMetadata(oldfd, newfd);
  }
  if (destination_target != DOS_FCHMOD_TARGET_NONE) {
    if (!destination_path_safe)
      return fail(ENOTSUP);
    const unsigned source_index = static_cast<unsigned>(oldfd);
    uint8_t target = destination_target;
    if (source_index < DOS_MAX_TRACKED_HANDLES &&
        DOSHandlePathValid[source_index] && DOSHandlePathSafe[source_index] &&
        sameDOSPath(destination_path, DOSHandlePaths[source_index]) &&
        DOSHandleFchmodTargets[source_index] != DOS_FCHMOD_TARGET_NONE)
      target = DOSHandleFchmodTargets[source_index];
    if (reapplyHandleFchmodTarget(destination_path, destination_identity,
                                  target) < 0)
      return -1;
  }
  return newfd;
}

// Commit translated bytes and DOS's file buffers without changing the open
// handle's logical offset. DOS 3.3 introduced AH=68h; older providers must not
// appear to have completed a commit merely because they ignored the function.
static int syncFileHandle(int fd) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (dos::isPipeDescriptor(fd))
    return fail(EINVAL);
  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return fail(-info);
  if (info & DOS_CHARACTER_DEVICE)
    return fail(EINVAL);

  RealModeRegisters version{};
  version.eax = 0x3000;
  const int result = callDOS(version);
  if (result < 0)
    return fail(-result);
  const unsigned major = version.eax & 0xff;
  const unsigned minor = (version.eax >> 8) & 0xff;
  if (major < 3 || (major == 3 && minor < 30))
    return fail(ENOTSUP);
  if (flushPendingWriteLF(fd) < 0)
    return -1;

  RealModeRegisters commit{};
  commit.eax = 0x6800;
  commit.ebx = fd;
  const int committed = callDOS(commit);
  return committed < 0 ? fail(-committed) : 0;
}

LLVM_LIBC_FUNCTION(int, fsync, (int fd)) { return syncFileHandle(fd); }
LLVM_LIBC_FUNCTION(int, fdatasync, (int fd)) { return syncFileHandle(fd); }

LLVM_LIBC_FUNCTION(int, setmode, (int fd, int mode)) {
  if (mode != O_BINARY && mode != O_TEXT)
    return fail(EINVAL);
  if (!validHandle(fd))
    return fail(EBADF);
  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return fail(-info);
  if (static_cast<unsigned>(fd) >= DOS_MAX_TRACKED_HANDLES)
    return fail(EBADF);

  const int previous = previousHandleMode(fd);
  if (previous != mode && flushPendingWriteLF(fd) < 0)
    return -1;
  DOSHandleMode[fd] = mode;
  DOSHandleModeInitialized[fd] = true;
  if (previous != mode)
    readState(fd).text_eof = false;
  return previous;
}

LLVM_LIBC_FUNCTION(int, isatty, (int fd)) {
  if (!validHandle(fd)) {
    fail(EBADF);
    return 0;
  }
  const int info = handleDeviceInfo(fd);
  if (info < 0) {
    fail(-info);
    return 0;
  }
  // Character devices with the console input or output attributes.
  if ((info & DOS_CHARACTER_DEVICE) && (info & 3))
    return 1;
  fail(ENOTTY);
  return 0;
}

LLVM_LIBC_FUNCTION(char *, dos32_getdcwd,
                   (unsigned drive, char *buffer, size_t size)) {
  if (!buffer || size == 0 || drive > 26) {
    fail(EINVAL);
    return nullptr;
  }

  if (drive == 0) {
    RealModeRegisters active_drive{};
    active_drive.eax = 0x1900;
    const int result = callDOS(active_drive);
    if (result < 0) {
      fail(-result);
      return nullptr;
    }
    drive = (result & 0xff) + 1;
    if (drive > 26) {
      fail(EIO);
      return nullptr;
    }
  }
  RealModeRegisters directory{};
  directory.eax = 0x7147;
  directory.ds = __llvm_libc_dos_transfer_segment;
  directory.edx = drive;
  directory.esi = DOS_LFN_FIND_DATA_OFFSET;
  int status = callDOSLFN(directory);
  unsigned path_offset = DOS_LFN_FIND_DATA_OFFSET;
  size_t path_capacity = dos::DOS_LFN_FIND_NAME_SIZE;
  if (status == DOS_LFN_UNSUPPORTED) {
    directory = {};
    directory.eax = 0x4700;
    directory.ds = __llvm_libc_dos_transfer_segment;
    directory.edx = drive;
    status = callDOS(directory);
    path_offset = 0;
    path_capacity = 64;
  }
  if (status < 0) {
    fail(-status);
    return nullptr;
  }

  char path[dos::DOS_LFN_FIND_NAME_SIZE];
  copyFromTransfer(path, path_capacity, path_offset);
  size_t length = 0;
  while (length < path_capacity && path[length])
    ++length;
  if (length == path_capacity) {
    fail(EIO);
    return nullptr;
  }
  size_t start = 0;
  if (length >= 2 && path[1] == ':')
    start = 2;
  if (start < length && (path[start] == '\\' || path[start] == '/'))
    ++start;
  if (size < length - start + 4) {
    fail(ERANGE);
    return nullptr;
  }
  buffer[0] = 'A' + (drive - 1);
  buffer[1] = ':';
  buffer[2] = '\\';
  size_t destination = 3;
  for (size_t i = start; i < length; ++i) {
    char character = path[i];
    if (character == '/')
      character = '\\';
    buffer[destination++] = character;
  }
  buffer[destination] = '\0';
  return buffer;
}

LLVM_LIBC_FUNCTION(char *, getcwd, (char *buffer, size_t size)) {
  return LIBC_NAMESPACE::dos32_getdcwd(0, buffer, size);
}

LLVM_LIBC_FUNCTION(int, remove, (const char *path)) {
  char canonical[DOS_TRUENAME_SIZE];
  const int saved_errno = libc_errno;
  const uint64_t identity = pathIdentity(path);
  const bool have_canonical =
      fchmodCanonicalPath(path, canonical, sizeof(canonical)) == 0;
  libc_errno = saved_errno;

  unsigned path_attributes = 0;
  bool lfn = false;
  if (getDOSPathAttributes(path, path_attributes, &lfn) < 0)
    return -1;

  if (path_attributes & dos::DOS_DIRECTORY_ATTRIBUTE) {
    if (removeDOSDirectory(path) < 0)
      return -1;
  } else {
    RealModeRegisters remove{};
    remove.eax = lfn ? 0x7141 : 0x4100;
    remove.ds = __llvm_libc_dos_transfer_segment;
    remove.edx = 0;
    int status = lfn ? callDOSLFN(remove) : callDOS(remove);
    if (status == DOS_LFN_UNSUPPORTED) {
      remove = {};
      remove.eax = 0x4100;
      remove.ds = __llvm_libc_dos_transfer_segment;
      status = callDOS(remove);
    }
    if (status < 0)
      return fail(-status);
  }
  if (have_canonical)
    invalidateHandlePath(canonical);
  else
    invalidateHandlePathIdentity(identity);
  return 0;
}

LLVM_LIBC_FUNCTION(int, unlink, (const char *path)) {
  char canonical[DOS_TRUENAME_SIZE];
  const int saved_errno = libc_errno;
  const uint64_t identity = pathIdentity(path);
  const bool have_canonical =
      fchmodCanonicalPath(path, canonical, sizeof(canonical)) == 0;
  libc_errno = saved_errno;
  if (copyPath(path) < 0)
    return -1;
  RealModeRegisters registers{};
  registers.eax = 0x7141;
  registers.ds = __llvm_libc_dos_transfer_segment;
  registers.edx = 0;
  int result = callDOSLFN(registers);
  if (result == DOS_LFN_UNSUPPORTED) {
    registers = {};
    registers.eax = 0x4100;
    registers.ds = __llvm_libc_dos_transfer_segment;
    result = callDOS(registers);
  }
  if (result < 0)
    return fail(-result);
  if (have_canonical)
    invalidateHandlePath(canonical);
  else
    invalidateHandlePathIdentity(identity);
  return 0;
}

LLVM_LIBC_FUNCTION(int, stat,
                   (const char *__restrict path,
                    struct stat *__restrict statbuf)) {
  return statPath(path, statbuf);
}

LLVM_LIBC_FUNCTION(int, lstat,
                   (const char *__restrict path,
                    struct stat *__restrict statbuf)) {
  // DOS filesystems have no symbolic links, so lstat has stat's semantics.
  return statPath(path, statbuf);
}

LLVM_LIBC_FUNCTION(int, fstat, (int fd, struct stat *statbuf)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (dos::isPipeDescriptor(fd)) {
    initializeStat(statbuf, 0, false, 0, {});
    statbuf->st_mode = (statbuf->st_mode & ~S_IFMT) | S_IFIFO;
    return 0;
  }

  const int info = handleDeviceInfo(fd);
  if (info < 0)
    return fail(-info);
  if (info & DOS_CHARACTER_DEVICE) {
    initializeStat(statbuf, 0, true, 0, {});
    return 0;
  }

  uint32_t previous_position = 0;
  int seek_result = seekDOSHandle(fd, 1, 0, previous_position);
  if (seek_result < 0)
    return fail(-seek_result);
  uint32_t size = 0;
  seek_result = seekDOSHandle(fd, 2, 0, size);
  uint32_t ignored_position = 0;
  const int restore_result =
      seekDOSHandle(fd, 0, previous_position, ignored_position);
  if (restore_result < 0)
    return fail(-restore_result);
  if (seek_result < 0)
    return fail(-seek_result);

  RealModeRegisters timestamp{};
  timestamp.eax = 0x5700;
  timestamp.ebx = fd;
  const int timestamp_result = callDOS(timestamp);
  if (timestamp_result < 0)
    return fail(-timestamp_result);
  uint8_t path_attributes = 0;
  const unsigned index = static_cast<unsigned>(fd);
  if (index < DOS_MAX_TRACKED_HANDLES) {
    const uint8_t target = DOSHandleFchmodTargets[index];
    if (target == DOS_FCHMOD_TARGET_READ_ONLY && DOSHandlePathSafe[index]) {
      path_attributes = 0x01;
    } else if (target == DOS_FCHMOD_TARGET_NONE) {
      struct stat path_status{};
      if (verifyTrackedHandlePath(fd, path_status) &&
          (path_status.st_mode & 0222) == 0)
        path_attributes = 0x01;
    }
  }
  initializeStat(statbuf, path_attributes, false, static_cast<off_t>(size),
                 dosDateTime(timestamp.edx, timestamp.ecx));
  return 0;
}

extern "C" bool __llvm_libc_timespec_get_utc(struct timespec *ts) {
  // Native DOS keeps a wall clock without an offset. Interpret that clock
  // as UTC. Read the date again to detect a rollover between DOS calls.
  RealModeRegisters date{}, time{}, next_date{};
  do {
    date.eax = 0x2a00;
    time.eax = 0x2c00;
    next_date.eax = 0x2a00;
    if (callDOS(date) < 0 || callDOS(time) < 0 || callDOS(next_date) < 0)
      return false;
  } while ((date.ecx & 0xffff) != (next_date.ecx & 0xffff) ||
           (date.edx & 0xffff) != (next_date.edx & 0xffff));

  struct tm calendar{};
  calendar.tm_year = (date.ecx & 0xffff) - 1900;
  calendar.tm_mon = ((date.edx >> 8) & 0xff) - 1;
  calendar.tm_mday = date.edx & 0xff;
  calendar.tm_hour = (time.ecx >> 8) & 0xff;
  calendar.tm_min = time.ecx & 0xff;
  calendar.tm_sec = (time.edx >> 8) & 0xff;
  const auto seconds = time_utils::mktime_internal(&calendar);
  if (!seconds)
    return false;
  ts->tv_sec = *seconds;
  ts->tv_nsec = (time.edx & 0xff) * 10000000L;
  return true;
}

// No scheduler or signal dispatch occurs between the save and restore. DOS
// dup handles share the kernel position, so this must remain a single
// cooperative operation and must not use the public read/seek entrypoints.
static ssize_t positionedIO(int fd, void *data, size_t count, off_t offset,
                            bool writing) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (count > INT32_MAX || offset < 0 || offset > INT32_MAX)
    return fail(EINVAL);
  if (count && !data)
    return fail(EFAULT);
  if (dos::isPipeDescriptor(fd))
    return fail(ESPIPE);
  int flags = 0;
  int status = dos::getHandleStatusFlags(fd, flags);
  if (status < 0)
    return fail(-status);
  if ((writing && (flags & O_ACCMODE) == O_RDONLY) ||
      (!writing && (flags & O_ACCMODE) == O_WRONLY))
    return fail(EBADF);
  int info = handleDeviceInfo(fd);
  if (info < 0)
    return fail(-info);
  if (info & DOS_CHARACTER_DEVICE)
    return fail(ESPIPE);
  auto &buffer = readBuffer(fd);
  if (buffer.pending_write_lf)
    return fail(EBUSY);
  uint32_t saved = 0;
  status = seekDOSHandle(fd, SEEK_CUR, 0, saved);
  if (status < 0)
    return fail(-status);
  if (saved > INT32_MAX)
    return fail(EOVERFLOW);
  uint32_t ignored = 0;
  status = seekDOSHandle(fd, SEEK_SET, static_cast<uint32_t>(offset), ignored);
  if (status < 0)
    return fail(-status);
  auto *bytes = static_cast<char *>(data);
  size_t done = 0, raw_done = 0;
  int error = 0;
  bool text = handleMode(fd) == O_TEXT;
  bool pending_cr = false;
  while (done < count) {
    if (!writing) {
      RealModeRegisters regs{};
      size_t chunk =
          text ? 1 : cpp::min(count - done, size_t(DOS32_TRANSFER_SIZE));
      regs.eax = 0x3f00;
      regs.ebx = fd;
      regs.ecx = chunk;
      regs.ds = __llvm_libc_dos_transfer_segment;
      int n = callDOS(regs);
      if (n < 0) {
        error = -n;
        break;
      }
      if (!n) {
        if (pending_cr)
          bytes[done++] = '\r';
        break;
      }
      if (!text) {
        copyFromTransfer(bytes + done, n);
        done += n;
        if (static_cast<size_t>(n) < chunk)
          break;
      } else {
        char ch;
        copyFromTransfer(&ch, 1);
        if (static_cast<unsigned char>(ch) == 0x1a) {
          if (pending_cr)
            bytes[done++] = '\r';
          break;
        }
        if (pending_cr) {
          bytes[done++] = ch == '\n' ? '\n' : '\r';
          pending_cr = false;
          if (ch == '\n' || done == count)
            continue;
        }
        if (ch == '\r')
          pending_cr = true;
        else
          bytes[done++] = ch;
      }
    } else {
      char translated[2];
      const char *source = bytes + done;
      size_t chunk = cpp::min(count - done, size_t(DOS32_TRANSFER_SIZE));
      if (text) {
        translated[0] = bytes[done] == '\n' ? '\r' : bytes[done];
        translated[1] = '\n';
        source = translated;
        chunk = bytes[done] == '\n' ? 2 : 1;
      }
      ssize_t n = dos::writeHandle(fd, source, chunk);
      if (n < 0) {
        error = -n;
        break;
      }
      if (!n) {
        error = ENOSPC;
        break;
      }
      // Keep shared read-ahead coherent if this write overlaps it.
      uint64_t start = static_cast<uint64_t>(offset) + raw_done;
      uint64_t buffer_start = saved >= buffer.size ? saved - buffer.size : 0;
      for (ssize_t i = 0; i < n; ++i) {
        uint64_t position = start + i;
        if (saved >= buffer.size && position >= buffer_start &&
            position < saved)
          buffer.buffer[position - buffer_start] = source[i];
      }
      raw_done += n;
      if (text) {
        if (static_cast<size_t>(n) == chunk)
          ++done;
        else
          error = ENOSPC;
      } else
        done += n;
      if (static_cast<size_t>(n) < chunk)
        break;
    }
  }
  status = seekDOSHandle(fd, SEEK_SET, saved, ignored);
  ssize_t result = status < 0       ? fail(-status)
                   : error && !done ? fail(error)
                                    : static_cast<ssize_t>(done);
  __llvm_libc_dos_dispatch_pending_signal();
  return result;
}

static int resizeDOSFile(int fd, uint32_t size) {
  uint32_t position = 0;
  const int seek_result = seekDOSHandle(fd, SEEK_SET, size, position);
  if (seek_result < 0)
    return -seek_result;

  // DOS INT 21h/AH=40h with CX=0 truncates at the current handle position.
  // Call the raw DOS service directly: the public write(fd, ..., 0) contract
  // is a no-op, and its O_APPEND path must not affect a requested file size.
  const ssize_t write_result = dos::writeHandle(fd, nullptr, 0);
  if (write_result < 0)
    return -static_cast<int>(write_result);
  return write_result == 0 ? 0 : EIO;
}

static int writeDOSZeroRange(int fd, uint32_t start, uint32_t end,
                             bool &changed) {
  uint32_t position = 0;
  const int seek_result = seekDOSHandle(fd, SEEK_SET, start, position);
  if (seek_result < 0)
    return -seek_result;

  uint64_t remaining = static_cast<uint64_t>(end) - start;
  while (remaining) {
    const size_t chunk = static_cast<size_t>(
        cpp::min(remaining, static_cast<uint64_t>(sizeof(DOS_ZERO_FILL_BUFFER))));
    const ssize_t written =
        dos::writeHandle(fd, DOS_ZERO_FILL_BUFFER, chunk);
    if (written < 0)
      return -static_cast<int>(written);
    if (written == 0)
      return ENOSPC;
    changed = true;
    if (static_cast<size_t>(written) > chunk)
      return EIO;
    remaining -= static_cast<size_t>(written);
  }
  return 0;
}

static bool truncateLengthToDOS(off_t length, uint32_t &dos_length) {
  if (length < 0) {
    fail(EINVAL);
    return false;
  }
  if (static_cast<uint64_t>(length) > UINT32_MAX) {
    fail(EFBIG);
    return false;
  }
  dos_length = static_cast<uint32_t>(length);
  return true;
}

static int truncateDOSHandle(int fd, uint32_t length) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (dos::isPipeDescriptor(fd))
    return fail(ESPIPE);

  int flags = 0;
  int result = dos::getHandleStatusFlags(fd, flags);
  if (result < 0)
    return fail(-result);
  if ((flags & O_ACCMODE) == O_RDONLY)
    return fail(EBADF);

  const int device_info = handleDeviceInfo(fd);
  if (device_info < 0)
    return fail(-device_info);
  if (device_info & DOS_CHARACTER_DEVICE)
    return fail(ESPIPE);

  const unsigned index = static_cast<unsigned>(fd);
  if (index < DOS_MAX_TRACKED_HANDLES && flushPendingWriteLF(fd) < 0)
    return -1;

  DOSHandleReadBuffer *buffer =
      index < DOS_MAX_TRACKED_HANDLES ? &readBuffer(fd) : nullptr;
  uint32_t raw_position = 0;
  result = seekDOSHandle(fd, SEEK_CUR, 0, raw_position);
  if (result < 0)
    return fail(-result);

  uint32_t logical_position = raw_position;
  if (buffer) {
    const size_t unread = buffer->size - buffer->position;
    if (unread > raw_position)
      return fail(EIO);
    logical_position -= static_cast<uint32_t>(unread);
  }

  uint32_t original_size = 0;
  result = seekDOSHandle(fd, SEEK_END, 0, original_size);
  if (result < 0) {
    const int saved_error = -result;
    uint32_t ignored = 0;
    seekDOSHandle(fd, SEEK_SET, raw_position, ignored);
    return fail(saved_error);
  }

  int operation_error = 0;
  bool size_changed = false;
  if (length < original_size) {
    operation_error = resizeDOSFile(fd, length);
    size_changed = operation_error == 0;
  } else if (length > original_size) {
    bool extension_started = false;
    operation_error =
        writeDOSZeroRange(fd, original_size, length, extension_started);
    if (operation_error == 0) {
      size_changed = true;
    } else if (extension_started) {
      // DOS may accept a short write before reporting a full disk. Restore the
      // original size where possible so a failed ftruncate does not leave a
      // partially zero-extended file behind.
      size_changed = resizeDOSFile(fd, original_size) != 0;
    }
  }

  uint32_t ignored = 0;
  const uint32_t restore_position =
      size_changed ? logical_position : raw_position;
  const int restore_result =
      seekDOSHandle(fd, SEEK_SET, restore_position, ignored);
  if (size_changed && buffer)
    resetHandleReadStateGroup(fd);

  if (operation_error)
    return fail(operation_error);
  if (restore_result < 0)
    return fail(-restore_result);
  return 0;
}

LLVM_LIBC_FUNCTION(int, ftruncate, (int fd, off_t length)) {
  uint32_t dos_length = 0;
  if (!truncateLengthToDOS(length, dos_length))
    return -1;
  return truncateDOSHandle(fd, dos_length);
}

LLVM_LIBC_FUNCTION(int, truncate, (const char *path, off_t length)) {
  if (!path)
    return fail(EFAULT);
  uint32_t dos_length = 0;
  if (!truncateLengthToDOS(length, dos_length))
    return -1;

  const int fd = open(path, O_WRONLY);
  if (fd < 0)
    return -1;
  const int result = truncateDOSHandle(fd, dos_length);
  if (result < 0) {
    const int saved_error = libc_errno;
    close(fd);
    libc_errno = saved_error;
    return -1;
  }
  return close(fd);
}

LLVM_LIBC_FUNCTION(ssize_t, pread,
                   (int fd, void *buffer, size_t count, off_t offset)) {
  return positionedIO(fd, buffer, count, offset, false);
}

LLVM_LIBC_FUNCTION(ssize_t, pwrite,
                   (int fd, const void *buffer, size_t count, off_t offset)) {
  return positionedIO(fd, const_cast<void *>(buffer), count, offset, true);
}

LLVM_LIBC_FUNCTION(off_t, lseek, (int fd, off_t offset, int whence)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (dos::isPipeDescriptor(fd))
    return fail(ESPIPE);
  if (offset < INT32_MIN || offset > INT32_MAX ||
      (whence != SEEK_SET && whence != SEEK_CUR && whence != SEEK_END) ||
      (whence == SEEK_SET && offset < 0))
    return fail(EINVAL);
  int64_t adjusted_offset = offset;
  const unsigned index = static_cast<unsigned>(fd);
  if (index < DOS_MAX_TRACKED_HANDLES) {
    auto &buffer = readBuffer(fd);
    if (flushPendingWriteLF(fd) < 0)
      return -1;
    if (whence == SEEK_CUR)
      adjusted_offset -= static_cast<int64_t>(buffer.size - buffer.position);
  }
  if (adjusted_offset < INT32_MIN || adjusted_offset > INT32_MAX)
    return fail(EINVAL);
  auto position = static_cast<uint32_t>(adjusted_offset);
  RealModeRegisters registers{};
  registers.eax = 0x4200 | whence;
  registers.ebx = fd;
  registers.ecx = position >> 16;
  registers.edx = position & 0xffff;
  const int result = callDOS(registers);
  if (result < 0)
    return fail(-result);
  if (index < DOS_MAX_TRACKED_HANDLES) {
    resetHandleReadStateGroup(fd);
  }
  return ((registers.edx & 0xffff) << 16) | static_cast<unsigned>(result);
}

LLVM_LIBC_FUNCTION(ssize_t, read, (int fd, void *buffer, size_t count)) {
  auto finishRead = [](ssize_t result) {
    __llvm_libc_dos_dispatch_pending_signal();
    return result;
  };
  if (!validHandle(fd))
    return finishRead(fail(EBADF));
  if (count > INT32_MAX)
    return finishRead(fail(EINVAL));
  if (!count)
    return finishRead(0);

  if (dos::isPipeDescriptor(fd)) {
    const ssize_t result = dos::readPipe(fd, buffer, count);
    return finishRead(result < 0 ? fail(-static_cast<int>(result)) : result);
  }

  auto *bytes = static_cast<char *>(buffer);
  const unsigned index = static_cast<unsigned>(fd);
  const bool tracked = readBufferEnabled(fd);
  if (handleMode(fd) == O_BINARY) {
    size_t consumed = 0;
    bool drained_short_buffer = false;
    if (tracked) {
      auto &read_buffer = readBuffer(fd);
      const size_t buffered = read_buffer.size - read_buffer.position;
      const size_t copied = cpp::min(count - consumed, buffered);
      for (size_t i = 0; i < copied; ++i)
        bytes[consumed + i] = read_buffer.buffer[read_buffer.position + i];
      read_buffer.position += copied;
      consumed += copied;
      drained_short_buffer = copied != 0 &&
                             read_buffer.position == read_buffer.size &&
                             !read_buffer.buffer_full;
    }
    if (drained_short_buffer)
      return finishRead(consumed);
    while (consumed < count) {
      RealModeRegisters registers{};
      const auto chunk =
          cpp::min(count - consumed, size_t(DOS32_TRANSFER_SIZE));
      registers.eax = 0x3f00;
      registers.ebx = fd;
      registers.ecx = chunk;
      registers.ds = __llvm_libc_dos_transfer_segment;
      const int result = callDOS(registers);
      if (result < 0)
        return finishRead(consumed ? static_cast<ssize_t>(consumed)
                                   : fail(-result));
      copyFromTransfer(bytes + consumed, result);
      consumed += result;
      if (static_cast<size_t>(result) < chunk)
        break;
    }
    return finishRead(consumed);
  }

  auto &state = readState(fd);
  auto &read_buffer = readBuffer(fd);
  size_t produced = 0;
  bool pending_cr = false;
  while (produced < count && !state.text_eof) {
    if (read_buffer.position == read_buffer.size) {
      RealModeRegisters registers{};
      registers.eax = 0x3f00;
      registers.ebx = fd;
      const size_t read_size = tracked ? sizeof(read_buffer.buffer) : 1;
      registers.ecx = read_size;
      registers.ds = __llvm_libc_dos_transfer_segment;
      const int result = callDOS(registers);
      if (result < 0) {
        if (pending_cr && read_buffer.position)
          --read_buffer.position;
        pending_cr = false;
        return finishRead(produced ? static_cast<ssize_t>(produced)
                                   : fail(-result));
      }
      read_buffer.position = 0;
      read_buffer.size = result;
      read_buffer.buffer_full = static_cast<size_t>(result) == read_size;
      if (result == 0) {
        state.text_eof = true;
        if (pending_cr) {
          bytes[produced++] = '\r';
          pending_cr = false;
        }
        break;
      }
      copyFromTransfer(read_buffer.buffer, result);
    }

    while (produced < count && !state.text_eof &&
           read_buffer.position < read_buffer.size) {
      const char raw = read_buffer.buffer[read_buffer.position];
      if (static_cast<unsigned char>(raw) == 0x1a) {
        state.text_eof = true;
        if (pending_cr) {
          bytes[produced++] = '\r';
          pending_cr = false;
        }
        break;
      }
      ++read_buffer.position;

      if (pending_cr) {
        pending_cr = false;
        bytes[produced++] = '\r';
        if (raw == '\n') {
          bytes[produced - 1] = '\n';
          continue;
        }
        if (produced == count) {
          --read_buffer.position;
          break;
        }
      }

      if (raw == '\r')
        pending_cr = true;
      else
        bytes[produced++] = raw;
    }

    if (state.text_eof ||
        (produced && read_buffer.position == read_buffer.size &&
         !read_buffer.buffer_full))
      break;
  }
  if (pending_cr) {
    if (read_buffer.position)
      --read_buffer.position;
    pending_cr = false;
  }
  return finishRead(produced);
}

LLVM_LIBC_FUNCTION(ssize_t, write, (int fd, const void *buffer, size_t count)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (count > INT32_MAX)
    return fail(EINVAL);
  auto *bytes = static_cast<const char *>(buffer);
  if (dos::isPipeDescriptor(fd)) {
    const ssize_t result = dos::writePipe(fd, buffer, count);
    return result < 0 ? fail(-result) : result;
  }
  const unsigned index = static_cast<unsigned>(fd);
  size_t consumed = 0;
  if (count && index < DOS_MAX_TRACKED_HANDLES) {
    auto &state = readState(fd);
    auto &buffer = readBuffer(fd);
    const bool resumes_newline = buffer.pending_write_lf &&
                                 buffer.pending_write_fd == index &&
                                 bytes[0] == '\n';
    const size_t unread = buffer.size - buffer.position;
    const bool append = DOSHandleAppend[index];
    if (append) {
      uint32_t position;
      const int result = seekDOSHandle(fd, SEEK_END, 0, position);
      if (result < 0)
        return fail(-result);
    }
    if (flushPendingWriteLF(fd, append) < 0)
      return -1;

    if (append) {
      if (unread || state.text_eof) {
        state = {};
        resetHandleReadStateGroup(fd);
      }
    } else {
      if (unread) {
        const int info = handleDeviceInfo(fd);
        if (info < 0)
          return fail(-info);
        if (!(info & DOS_CHARACTER_DEVICE)) {
          if (unread > static_cast<size_t>(INT32_MAX))
            return fail(EINVAL);
          uint32_t position;
          const int result = seekDOSHandle(
              fd, SEEK_CUR,
              static_cast<uint32_t>(-static_cast<int32_t>(unread)), position);
          if (result < 0)
            return fail(-result);
          state = {};
          resetHandleReadStateGroup(fd);
        }
      } else if (state.text_eof) {
        // Only an EOF marker needs a device check when no buffered raw bytes
        // remain. Untouched and ordinary raw descriptors keep the fast path.
        const int info = handleDeviceInfo(fd);
        if (info >= 0 && !(info & DOS_CHARACTER_DEVICE)) {
          state = {};
          resetHandleReadStateGroup(fd);
        }
      }
    }

    if (DOSHandlePendingLFRetryCredit[index]) {
      DOSHandlePendingLFRetryCredit[index] = false;
      if (bytes[0] == '\n')
        consumed = 1;
    }
    if (resumes_newline)
      consumed = 1;
  }

  if (handleMode(fd) == O_TEXT) {
    char translated[DOS32_TRANSFER_SIZE];
    while (consumed < count) {
      size_t source_count = 0;
      size_t translated_size = 0;
      while (consumed + source_count < count) {
        const char byte = bytes[consumed + source_count];
        const size_t expanded_size = byte == '\n' ? 2 : 1;
        if (translated_size + expanded_size > sizeof(translated))
          break;
        if (byte == '\n')
          translated[translated_size++] = '\r';
        translated[translated_size++] = byte;
        ++source_count;
      }

      const auto result = dos::writeHandle(fd, translated, translated_size);
      if (result < 0)
        return consumed ? static_cast<ssize_t>(consumed) : fail(-result);
      if (result == 0)
        return consumed ? static_cast<ssize_t>(consumed) : fail(ENOSPC);

      size_t written_source = 0;
      size_t emitted = 0;
      bool split_newline = false;
      while (written_source < source_count) {
        const size_t expanded_size =
            bytes[consumed + written_source] == '\n' ? 2 : 1;
        if (emitted + expanded_size <= static_cast<size_t>(result)) {
          emitted += expanded_size;
          ++written_source;
          continue;
        }
        split_newline = expanded_size == 2 && emitted < result;
        break;
      }
      consumed += written_source;
      if (static_cast<size_t>(result) < translated_size) {
        if (split_newline) {
          auto &write_buffer = readBuffer(fd);
          write_buffer.pending_write_lf = true;
          write_buffer.pending_write_append = DOSHandleAppend[index];
          write_buffer.pending_write_fd = index;
        }
        return consumed;
      }
    }
    return consumed;
  }

  while (consumed < count) {
    const auto chunk = cpp::min(count - consumed, size_t(DOS32_TRANSFER_SIZE));
    const auto result = dos::writeHandle(fd, bytes + consumed, chunk);
    if (result < 0)
      return consumed ? static_cast<ssize_t>(consumed) : fail(-result);
    if (result == 0)
      return consumed ? static_cast<ssize_t>(consumed) : fail(ENOSPC);
    consumed += result;
    if (static_cast<size_t>(result) < chunk)
      break;
  }
  return consumed;
}

} // namespace LIBC_NAMESPACE_DECL
