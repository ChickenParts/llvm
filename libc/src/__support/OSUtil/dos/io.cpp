// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "io.h"

#include "hdr/errno_macros.h"
#include "hdr/types/struct_timespec.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "include/llvm-libc-macros/file-seek-macros.h"
#include "src/__support/CPP/algorithm.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/fcntl/open.h"
#include "src/stdio/remove.h"
#include "src/sys/stat/fstat.h"
#include "src/sys/stat/lstat.h"
#include "src/sys/stat/stat.h"
#include "src/time/time_utils.h"
#include "src/unistd/close.h"
#include "src/unistd/getcwd.h"
#include "src/unistd/isatty.h"
#include "src/unistd/lseek.h"
#include "src/unistd/read.h"
#include "src/unistd/write.h"
#include "startup/dos/startup.h"

#include <stddef.h>
#include <stdint.h>

extern "C" {
uint16_t __llvm_libc_dos_transfer_segment;
uint32_t __llvm_libc_dos_transfer_offset;
uint16_t __llvm_libc_dos_environment_segment;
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

int callDOS(RealModeRegisters &registers) {
  unsigned function = 0x0300;
  auto *frame = &registers;
  unsigned char failed;
  asm volatile("int $0x31\n\tsetc %0"
               : "=qm"(failed), "+a"(function), "+D"(frame)
               : "b"(0x21), "c"(0)
               : "cc", "memory");
  if (failed)
    return -EIO;
  if (registers.flags & 1)
    return -dosError(registers.eax & 0xffff);
  return registers.eax & 0xffff;
}

void copyToTransfer(const void *buffer, size_t size) {
  // FS retains the conventional loader selector. Restore ES before the
  // compiler accesses any extended-memory destination.
  auto destination = __llvm_libc_dos_transfer_offset;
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

int copyPath(const char *path, size_t limit = DOS32_TRANSFER_SIZE) {
  size_t length = 0;
  while (length < limit && path[length]) {
    if (path[length] == '*' || path[length] == '?')
      return fail(EINVAL);
    ++length;
  }
  if (length == limit)
    return fail(EINVAL);
  if (!length)
    return fail(ENOENT);
  copyToTransfer(path, length + 1);
  return 0;
}

struct FarPointer {
  uint16_t offset;
  uint16_t segment;
};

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

int statPath(const char *path, struct stat *statbuf) {
  if (copyPath(path, DOS_DTA_OFFSET) < 0)
    return -1;

  RealModeRegisters attributes{};
  attributes.eax = 0x4300;
  attributes.ds = __llvm_libc_dos_transfer_segment;
  const int attribute_result = callDOS(attributes);
  if (attribute_result < 0)
    return fail(-attribute_result);
  const auto path_attributes = static_cast<uint8_t>(attributes.ecx);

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

} // namespace

extern "C" int __llvm_libc_dos_exec_wait(const char *path,
                                         const char *command_tail) {
  ExecTransfer transfer{};
  size_t path_length = 0;
  for (; path[path_length]; ++path_length) {
    if (path_length == sizeof(transfer.path) - 1)
      return fail(EINVAL);
    transfer.path[path_length] = path[path_length];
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
  const int result = callDOS(exec);
  if (result < 0)
    return fail(-result);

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

ssize_t dos::writeHandle(unsigned handle, const char *buffer, size_t size) {
  copyToTransfer(buffer, size);
  RealModeRegisters registers{};
  registers.eax = 0x4000;
  registers.ebx = handle;
  registers.ecx = size;
  registers.ds = __llvm_libc_dos_transfer_segment;
  return callDOS(registers);
}

LLVM_LIBC_FUNCTION(int, open, (const char *path, int flags, ...)) {
  const unsigned access = flags & O_ACCMODE;
  if (access > O_RDWR || (flags & ~(O_ACCMODE | O_CREAT | O_EXCL | O_TRUNC)) ||
      ((flags & O_TRUNC) && access == O_RDONLY))
    return fail(EINVAL);

  if (copyPath(path) < 0)
    return -1;

  RealModeRegisters registers{};
  registers.ds = __llvm_libc_dos_transfer_segment;
  if (flags & (O_CREAT | O_TRUNC)) {
    // DOS 4+ extended open. The low nibble controls existing files,
    // and bit 4 permits creating a missing file.
    registers.eax = 0x6c00;
    registers.ebx = access;
    if ((flags & (O_CREAT | O_EXCL)) != (O_CREAT | O_EXCL))
      registers.edx = (flags & O_TRUNC) ? 2 : 1;
    if (flags & O_CREAT)
      registers.edx |= 0x10;
  } else {
    registers.eax = 0x3d00 | access;
  }
  const int result = callDOS(registers);
  return result < 0 ? fail(-result) : result;
}

LLVM_LIBC_FUNCTION(int, close, (int fd)) {
  if (!validHandle(fd))
    return fail(EBADF);
  RealModeRegisters registers{};
  registers.eax = 0x3e00;
  registers.ebx = fd;
  const int result = callDOS(registers);
  return result < 0 ? fail(-result) : 0;
}

LLVM_LIBC_FUNCTION(int, isatty, (int fd)) {
  if (!validHandle(fd)) {
    fail(EBADF);
    return 0;
  }
  RealModeRegisters info{};
  info.eax = 0x4400;
  info.ebx = fd;
  const int result = callDOS(info);
  if (result < 0) {
    fail(-result);
    return 0;
  }
  // Character devices with the console input or output attributes.
  if ((info.edx & 0x80) && (info.edx & 3))
    return 1;
  fail(ENOTTY);
  return 0;
}

LLVM_LIBC_FUNCTION(char *, getcwd, (char *buffer, size_t size)) {
  if (!buffer || size == 0) {
    fail(EINVAL);
    return nullptr;
  }

  RealModeRegisters drive{};
  drive.eax = 0x1900;
  const int result = callDOS(drive);
  if (result < 0) {
    fail(-result);
    return nullptr;
  }
  RealModeRegisters directory{};
  directory.eax = 0x4700;
  directory.ds = __llvm_libc_dos_transfer_segment;
  const int status = callDOS(directory);
  if (status < 0) {
    fail(-status);
    return nullptr;
  }

  // DOS returns at most 63 characters without a drive or leading separator.
  char path[64];
  copyFromTransfer(path, sizeof(path));
  size_t length = 0;
  while (length < sizeof(path) && path[length])
    ++length;
  if (length == sizeof(path) || size < length + 4) {
    fail(ERANGE);
    return nullptr;
  }
  buffer[0] = 'A' + (result & 0xff);
  buffer[1] = ':';
  buffer[2] = '\\';
  for (size_t i = 0; i <= length; ++i)
    buffer[i + 3] = path[i];
  return buffer;
}

LLVM_LIBC_FUNCTION(int, remove, (const char *path)) {
  if (copyPath(path) < 0)
    return -1;
  RealModeRegisters attributes{};
  attributes.eax = 0x4300;
  attributes.ds = __llvm_libc_dos_transfer_segment;
  const int result = callDOS(attributes);
  if (result < 0)
    return fail(-result);
  RealModeRegisters remove{};
  remove.eax = (attributes.ecx & 0x10) ? 0x3a00 : 0x4100;
  remove.ds = __llvm_libc_dos_transfer_segment;
  const int status = callDOS(remove);
  return status < 0 ? fail(-status) : 0;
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

  RealModeRegisters device{};
  device.eax = 0x4400;
  device.ebx = fd;
  const int device_result = callDOS(device);
  if (device_result < 0)
    return fail(-device_result);
  if (device.edx & 0x80) {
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
  initializeStat(statbuf, 0, false, static_cast<off_t>(size),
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

LLVM_LIBC_FUNCTION(off_t, lseek, (int fd, off_t offset, int whence)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (offset < INT32_MIN || offset > INT32_MAX ||
      (whence != SEEK_SET && whence != SEEK_CUR && whence != SEEK_END) ||
      (whence == SEEK_SET && offset < 0))
    return fail(EINVAL);
  auto position = static_cast<uint32_t>(offset);
  RealModeRegisters registers{};
  registers.eax = 0x4200 | whence;
  registers.ebx = fd;
  registers.ecx = position >> 16;
  registers.edx = position & 0xffff;
  const int result = callDOS(registers);
  if (result < 0)
    return fail(-result);
  return ((registers.edx & 0xffff) << 16) | static_cast<unsigned>(result);
}

LLVM_LIBC_FUNCTION(ssize_t, read, (int fd, void *buffer, size_t count)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (count > INT32_MAX)
    return fail(EINVAL);
  auto *bytes = static_cast<char *>(buffer);
  size_t consumed = 0;
  while (consumed < count) {
    RealModeRegisters registers{};
    const auto chunk = cpp::min(count - consumed, size_t(DOS32_TRANSFER_SIZE));
    registers.eax = 0x3f00;
    registers.ebx = fd;
    registers.ecx = chunk;
    registers.ds = __llvm_libc_dos_transfer_segment;
    const int result = callDOS(registers);
    if (result < 0)
      return consumed ? static_cast<ssize_t>(consumed) : fail(-result);
    copyFromTransfer(bytes + consumed, result);
    consumed += result;
    if (static_cast<size_t>(result) < chunk)
      break;
  }
  return consumed;
}

LLVM_LIBC_FUNCTION(ssize_t, write, (int fd, const void *buffer, size_t count)) {
  if (!validHandle(fd))
    return fail(EBADF);
  if (count > INT32_MAX)
    return fail(EINVAL);
  auto *bytes = static_cast<const char *>(buffer);
  size_t consumed = 0;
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
