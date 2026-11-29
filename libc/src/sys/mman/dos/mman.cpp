// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "src/sys/mman/mmap.h"
#include "src/sys/mman/mprotect.h"
#include "src/sys/mman/munmap.h"

#include "hdr/errno_macros.h"
#include "include/llvm-libc-macros/dos/sys-mman-macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/string/memset.h"
#include "startup/dos/startup.h"

#include <stdint.h>

enum class DOS32MapState : unsigned char { Free, Writable, Guard };

extern "C" {
extern uint32_t __llvm_libc_dos_image_handle;
extern unsigned char __llvm_libc_dos_mmap_arena[];
extern unsigned char __dos32_mmap_size;
extern DOS32MapState __llvm_libc_dos_mmap_page_state[];
unsigned __llvm_libc_dos_get_ds();
int __llvm_libc_dos_dpmi_get_segment_base(unsigned selector, uint32_t *base);
unsigned __llvm_libc_dos_set_page_attributes(uint32_t handle, uint32_t offset,
                                             const uint16_t *attributes);
}

namespace LIBC_NAMESPACE_DECL {
namespace {

constexpr size_t PageSize = DOS32_PAGE_SIZE;
size_t arenaSize() { return reinterpret_cast<uintptr_t>(&__dos32_mmap_size); }
size_t pageLimit() { return arenaSize() / PageSize; }
constexpr int ReadWrite = PROT_READ | PROT_WRITE;

using State = DOS32MapState;
State *const Pages = __llvm_libc_dos_mmap_page_state;

size_t pageCount(size_t size) { return (size + PageSize - 1) / PageSize; }

bool pageRange(void *address, size_t size, size_t &first, size_t &count) {
  const auto base = reinterpret_cast<uintptr_t>(__llvm_libc_dos_mmap_arena);
  const auto offset = reinterpret_cast<uintptr_t>(address) - base;
  if (!size || offset >= arenaSize() || offset % PageSize ||
      size > arenaSize() - offset)
    return false;
  first = offset / PageSize;
  count = pageCount(size);
  return true;
}

unsigned char *pageAddress(size_t index) {
  return __llvm_libc_dos_mmap_arena + index * PageSize;
}

int setPage(size_t index, bool commit) {
  // Set the page type to committed and read/write, or to uncommitted.
  const uint16_t attributes = commit ? 0x9 : 0;
  const unsigned result = __llvm_libc_dos_set_page_attributes(
      __llvm_libc_dos_image_handle,
      reinterpret_cast<uintptr_t>(pageAddress(index)), &attributes);
  if (result == 0)
    return 0;
  switch (result & 0xffff) {
  case 0x8012:
  case 0x8013:
  case 0x8014:
    return ENOMEM;
  default:
    return ENOTSUP;
  }
}

bool isZeroPage(size_t index) {
  for (size_t i = 0; i < PageSize; ++i)
    if (pageAddress(index)[i] != 0)
      return false;
  return true;
}

int fail(int error) {
  libc_errno = error;
  return -1;
}

} // namespace

LLVM_LIBC_FUNCTION(void *, mmap,
                   (void *, size_t size, int prot, int flags, int fd,
                    off_t offset)) {
  if (!size || offset != 0) {
    libc_errno = EINVAL;
    return MAP_FAILED;
  }
  if (flags != (MAP_PRIVATE | MAP_ANONYMOUS) || fd != -1 ||
      (prot != ReadWrite && prot != PROT_NONE)) {
    libc_errno = ENOTSUP;
    return MAP_FAILED;
  }
  if (size > arenaSize()) {
    libc_errno = ENOMEM;
    return MAP_FAILED;
  }

  uint32_t base = 0;
  if (__llvm_libc_dos_page_size() != PageSize ||
      __llvm_libc_dos_dpmi_get_segment_base(__llvm_libc_dos_get_ds(), &base) ||
      base % PageSize != 0) {
    libc_errno = ENOTSUP;
    return MAP_FAILED;
  }

  const size_t needed = pageCount(size);
  size_t consecutive = 0;
  for (size_t i = 0; i < pageLimit(); ++i) {
    if (Pages[i] != State::Free) {
      consecutive = 0;
      continue;
    }
    if (++consecutive != needed)
      continue;

    const bool writable = prot == ReadWrite;
    const size_t first = i + 1 - needed;
    for (size_t page = first; page <= i; ++page) {
      if (const int error = setPage(page, writable)) {
        // No mapping has been published. Release any pages committed by this
        // request. Future allocations still set page attributes and zero-fill.
        if (writable)
          for (size_t previous = first; previous < page; ++previous)
            (void)setPage(previous, false);
        libc_errno = error;
        return MAP_FAILED;
      }
    }
    for (size_t page = first; page <= i; ++page)
      Pages[page] = writable ? State::Writable : State::Guard;
    if (writable)
      LIBC_NAMESPACE::memset(pageAddress(first), 0, needed * PageSize);
    return pageAddress(first);
  }
  libc_errno = ENOMEM;
  return MAP_FAILED;
}

LLVM_LIBC_FUNCTION(int, mprotect, (void *address, size_t size, int prot)) {
  size_t first, count;
  if (!pageRange(address, size, first, count))
    return fail(EINVAL);
  if (prot != ReadWrite && prot != PROT_NONE)
    return fail(ENOTSUP);
  const bool writable = prot == ReadWrite;
  const State desired = writable ? State::Writable : State::Guard;
  for (size_t page = first; page < first + count; ++page) {
    if (Pages[page] == State::Free)
      return fail(ENOMEM);
    // DPMI uncommit releases the contents. Limit guard transitions to zero
    // pages so a later recommit can restore the original bytes.
    if (!writable && Pages[page] != desired && !isZeroPage(page))
      return fail(ENOTSUP);
  }
  for (size_t page = first; page < first + count; ++page) {
    if (Pages[page] == desired)
      continue;
    if (const int error = setPage(page, writable))
      return fail(error);
    Pages[page] = desired;
    if (writable)
      LIBC_NAMESPACE::memset(pageAddress(page), 0, PageSize);
  }
  return 0;
}

LLVM_LIBC_FUNCTION(int, munmap, (void *address, size_t size)) {
  size_t first, count;
  if (!pageRange(address, size, first, count))
    return fail(EINVAL);
  for (size_t page = first; page < first + count; ++page) {
    if (Pages[page] == State::Writable)
      if (const int error = setPage(page, false))
        return fail(error);
    Pages[page] = State::Free;
  }
  return 0;
}

} // namespace LIBC_NAMESPACE_DECL
