// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "hdr/errno_macros.h"
#include "src/__support/OSUtil/baremetal/io.h"
#include "startup/dos/startup.h"
#include <stdint.h>

extern "C" {
uint16_t __llvm_libc_dos_transfer_segment;
uint32_t __llvm_libc_dos_transfer_offset;
}

namespace LIBC_NAMESPACE_DECL {

struct __llvm_libc_stdio_cookie {
  unsigned handle;
};

extern "C" {
__llvm_libc_stdio_cookie __llvm_libc_stdout_cookie = {1};
__llvm_libc_stdio_cookie __llvm_libc_stderr_cookie = {2};
}

namespace {

// DPMI 0300h simulated real-mode interrupt register image.
struct __attribute__((packed)) RealModeRegisters {
  uint32_t edi, esi, ebp, reserved, ebx, edx, ecx, eax;
  uint16_t flags, es, ds, fs, gs, ip, cs, sp, ss;
};

static_assert(sizeof(RealModeRegisters) == 50);

ssize_t writeHandle(unsigned handle, const char *buffer, size_t size) {
  // DOS accepts a real-mode buffer, while normal libc pointers refer to
  // extended memory. FS retains the writable conventional loader selector.
  auto destination = __llvm_libc_dos_transfer_offset;
  auto count = size;
  asm volatile("pushl %%es\n\t"
               "pushl %%fs\n\t"
               "popl %%es\n\t"
               "rep movsb\n\t"
               "popl %%es"
               : "+D"(destination), "+S"(buffer), "+c"(count)
               :
               : "memory");

  RealModeRegisters registers{};
  registers.eax = 0x4000;
  registers.ebx = handle;
  registers.ecx = size;
  registers.ds = __llvm_libc_dos_transfer_segment;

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
    return (registers.eax & 0xffff) == 6 ? -EBADF : -EIO;
  return registers.eax & 0xffff;
}

} // namespace

extern "C" ssize_t __llvm_libc_stdio_write(void *cookie, const char *buffer,
                                           size_t size) {
  unsigned handle = static_cast<__llvm_libc_stdio_cookie *>(cookie)->handle;
  size_t consumed = 0;
  while (consumed != size) {
    const size_t remaining = size - consumed;
    const size_t limit =
        remaining > DOS32_TRANSFER_SIZE ? consumed + DOS32_TRANSFER_SIZE : size;
    size_t end = consumed;
    while (end != limit && buffer[end] != '\n')
      ++end;
    if (end != consumed) {
      ssize_t written = writeHandle(handle, buffer + consumed, end - consumed);
      if (written < 0)
        return consumed ? static_cast<ssize_t>(consumed) : written;
      consumed += written;
      if (consumed != end)
        return consumed;
    }
    if (consumed != size && buffer[consumed] == '\n') {
      ssize_t written = writeHandle(handle, "\r\n", 2);
      if (written != 2)
        return consumed ? static_cast<ssize_t>(consumed)
                        : (written < 0 ? written : -EIO);
      ++consumed;
    }
  }
  return consumed;
}

extern "C" [[noreturn]] void __llvm_libc_exit(int status) {
  asm volatile("int $0x21" : : "a"(0x4c00 | (status & 0xff)) : "cc", "memory");
  __builtin_trap();
}

} // namespace LIBC_NAMESPACE_DECL
