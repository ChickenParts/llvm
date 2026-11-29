// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
#define LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H

#include "hdr/types/mode_t.h"
#include "hdr/types/size_t.h"
#include "hdr/types/ssize_t.h"
#include "src/__support/macros/config.h"

#include <stdint.h>

namespace LIBC_NAMESPACE_DECL {

int setmode(int fd, int mode);
char *dos32_getdcwd(unsigned drive, char *buffer, size_t size);

namespace dos {

constexpr unsigned DOS_MAX_TRACKED_HANDLES = 256;

// The single-thread SDK links without a scheduler. When available, the
// pthread hook runs other tasks and returns any interrupt as a positive errno.
extern "C" int __dos32_pthread_poll_interrupt(void) __attribute__((weak));

inline int waitForIOProgress() {
  return __dos32_pthread_poll_interrupt ? __dos32_pthread_poll_interrupt() : 0;
}

int createPipe(int pipefd[2]);
int openPipeReservation(int access);
bool isPipeDescriptor(int fd);
ssize_t readPipe(int fd, void *buffer, size_t count);
ssize_t writePipe(int fd, const void *buffer, size_t count);
void closePipeDescriptor(int fd);
void duplicatePipeDescriptor(int oldfd, int newfd);
int getPipeStatusFlags(int fd, int &flags);
int setPipeStatusFlags(int fd, int flags);
int queryPipeReadiness(int fd, bool want_read, bool want_write,
                       bool &read_ready, bool &write_ready, bool &hangup,
                       bool &error);

int getDescriptorFlags(int fd, int &flags);
int setDescriptorFlags(int fd, int flags);
int getHandleStatusFlags(int fd, int &flags);
int setHandleStatusFlags(int fd, int flags);
int setHandleReadOnly(int fd, bool read_only);
mode_t setUmask(mode_t mask);
mode_t applyUmask(mode_t mode);

// The private DOS directory-search ABI uses caller-owned opaque storage. Keep
// this large enough for future search state while the current implementation
// needs only the DOS search handle or the legacy DTA.
constexpr size_t DOS_LFN_FIND_STATE_SIZE = 64;
constexpr size_t DOS_LFN_FIND_NAME_SIZE = 260;
constexpr unsigned DOS_DIRECTORY_ATTRIBUTE = 0x10;

// Transfer at most DOS32_TRANSFER_SIZE bytes and return negative errno on
// error.
ssize_t writeHandle(unsigned handle, const char *buffer, size_t size);

// Standard streams keep their historical stdio translation until setmode has
// explicitly selected a descriptor mode.
bool descriptorModeIsSet(int fd);

// Query DOS handle readiness without reading or writing through the handle.
// Returns zero or a negative errno value. Local disk files are always ready,
// including at EOF; character devices use DOS IOCTL readiness status.
int queryHandleReadiness(int fd, bool want_read, bool want_write,
                         bool &read_ready, bool &write_ready,
                         bool *hangup = nullptr, bool *error = nullptr);

} // namespace dos

// Execute an explicit DOS pathname synchronously with the inherited
// environment. Return DOS's termination type and status in AH and AL, or
// return -1 and set errno when DOS could not load the child.
extern "C" int __llvm_libc_dos_exec_wait(const char *path,
                                         const char *command_tail);

// Private LLVM Support directory-search interface. The caller must zero the
// state before its first use and keep it alive until close_ex. Return 0 when
// an entry is produced, 1 at end of search, and -1 with errno on error. The
// first/next routines close the search on end or error; close_ex also handles
// early iterator destruction and is safe to call repeatedly. Size, date, and
// time outputs are optional; attributes and the name buffer are required.
extern "C" int __llvm_libc_dos_find_first_ex(
    const char *pattern, void *state, size_t state_size, char *name,
    size_t name_size, unsigned *attributes, uint32_t *size, uint16_t *date,
    uint16_t *time);
extern "C" int __llvm_libc_dos_find_next_ex(
    void *state, size_t state_size, char *name, size_t name_size,
    unsigned *attributes, uint32_t *size, uint16_t *date, uint16_t *time);
extern "C" int __llvm_libc_dos_find_close_ex(void *state, size_t state_size);
extern "C" int __llvm_libc_dos_true_name(const char *path, char *result,
                                          size_t result_size);
extern "C" int __llvm_libc_dos_mkdir(const char *path, mode_t mode);
extern "C" int __llvm_libc_dos_set_readonly(const char *path, int read_only);
extern "C" int __llvm_libc_dos_chdir(const char *path);
extern "C" int __llvm_libc_dos_rmdir(const char *path);

} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_SRC___SUPPORT_OSUTIL_DOS_IO_H
