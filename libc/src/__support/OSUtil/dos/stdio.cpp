// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "io.h"

#include "hdr/errno_macros.h"
#include "src/__support/File/file.h"
#include "src/__support/OSUtil/baremetal/io.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/stdio/fileno.h"
#include "src/unistd/read.h"
#include "src/unistd/write.h"
#include "startup/dos/startup.h"

namespace LIBC_NAMESPACE_DECL {

extern "C" void __llvm_libc_dos_signal_shutdown(void);

struct __llvm_libc_stdio_cookie {
  unsigned handle;
};

extern "C" {
__llvm_libc_stdio_cookie __llvm_libc_stdin_cookie = {0};
__llvm_libc_stdio_cookie __llvm_libc_stdout_cookie = {1};
__llvm_libc_stdio_cookie __llvm_libc_stderr_cookie = {2};
}

LLVM_LIBC_FUNCTION(int, fileno, (::FILE * stream)) {
  auto result = get_fileno(reinterpret_cast<File *>(stream));
  if (!result.has_value()) {
    libc_errno = result.error();
    return -1;
  }
  return result.value();
}

extern "C" ssize_t __llvm_libc_stdio_read(void *cookie, char *buffer,
                                          size_t size) {
  const auto handle = static_cast<__llvm_libc_stdio_cookie *>(cookie)->handle;
  const auto count = LIBC_NAMESPACE::read(handle, buffer, size);
  return count < 0 ? -static_cast<int>(libc_errno) : count;
}

extern "C" ssize_t __llvm_libc_stdio_write(void *cookie, const char *buffer,
                                           size_t size) {
  unsigned handle = static_cast<__llvm_libc_stdio_cookie *>(cookie)->handle;
  if (dos::descriptorModeIsSet(static_cast<int>(handle))) {
    const auto result = LIBC_NAMESPACE::write(static_cast<int>(handle), buffer,
                                              size);
    return result < 0 ? -static_cast<int>(libc_errno) : result;
  }

  size_t consumed = 0;
  while (consumed != size) {
    const size_t remaining = size - consumed;
    const size_t limit =
        remaining > DOS32_TRANSFER_SIZE ? consumed + DOS32_TRANSFER_SIZE : size;
    size_t end = consumed;
    while (end != limit && buffer[end] != '\n')
      ++end;
    if (end != consumed) {
      ssize_t written =
          dos::writeHandle(handle, buffer + consumed, end - consumed);
      if (written < 0)
        return consumed ? static_cast<ssize_t>(consumed) : written;
      consumed += written;
      if (consumed != end)
        return consumed;
    }
    if (consumed != size && buffer[consumed] == '\n') {
      ssize_t written = dos::writeHandle(handle, "\r\n", 2);
      if (written != 2)
        return consumed ? static_cast<ssize_t>(consumed)
                        : (written < 0 ? written : -EIO);
      ++consumed;
    }
  }
  return consumed;
}

extern "C" [[noreturn]] void __llvm_libc_exit(int status) {
  __llvm_libc_dos_signal_shutdown();
  asm volatile("int $0x21" : : "a"(0x4c00 | (status & 0xff)) : "cc", "memory");
  __builtin_trap();
}

} // namespace LIBC_NAMESPACE_DECL
