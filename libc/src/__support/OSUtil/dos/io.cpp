// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "io.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/fcntl-macros.h"
#include "include/llvm-libc-macros/file-seek-macros.h"
#include "src/__support/CPP/algorithm.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/fcntl/open.h"
#include "src/unistd/close.h"
#include "src/unistd/lseek.h"
#include "src/unistd/read.h"
#include "src/unistd/write.h"
#include "startup/dos/startup.h"

#include <stdint.h>

extern "C" {
uint16_t __llvm_libc_dos_transfer_segment;
uint32_t __llvm_libc_dos_transfer_offset;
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
    return ENOENT;
  case 4:
    return EMFILE;
  case 5:
  case 32:
  case 33:
    return EACCES;
  case 6:
    return EBADF;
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

void copyFromTransfer(void *buffer, size_t size) {
  auto source = __llvm_libc_dos_transfer_offset;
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

} // namespace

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

  size_t length = 0;
  while (length < DOS32_TRANSFER_SIZE && path[length])
    ++length;
  if (length == DOS32_TRANSFER_SIZE)
    return fail(EINVAL);
  copyToTransfer(path, length + 1);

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
