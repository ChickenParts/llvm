// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/Support/Memory.h"
#include "llvm/Support/Process.h"
#include <fcntl.h>
#include <stdio.h>
#include <unistd.h>

using llvm::sys::Process;

static bool checkWritableMemory() {
  using llvm::sys::Memory;
  auto PageSize = Process::getPageSize();
  if (!PageSize) {
    llvm::consumeError(PageSize.takeError());
    return false;
  }

  std::error_code EC;
  constexpr unsigned ReadWrite = Memory::MF_READ | Memory::MF_WRITE;
  auto Block = Memory::allocateMappedMemory(113, nullptr, ReadWrite, EC);
  auto *Bytes = static_cast<unsigned char *>(Block.base());
  if (EC || !Bytes || reinterpret_cast<uintptr_t>(Bytes) % *PageSize ||
      Block.allocatedSize() < 113)
    return false;
  Bytes[112] = 123;
  bool Passed = Bytes[112] == 123 &&
                !Memory::protectMappedMemory(Block, ReadWrite) &&
                Memory::protectMappedMemory(Block, Memory::MF_READ) ==
                    std::errc::operation_not_supported;
  return !Memory::releaseMappedMemory(Block) && !Block.base() && Passed;
}

int main() {
  if (Process::getProcessId() <= 0 || Process::FixupStandardFileDescriptors())
    return 1;
  if (Process::GetEnv("LLVM_DOS_PROCESS") != "NATIVE")
    return 2;
  if (Process::StandardOutIsDisplayed() || Process::StandardOutHasColors())
    return 3;

  llvm::sys::TimePoint<> Now;
  std::chrono::nanoseconds UserTime, SystemTime;
  Process::GetTimeUsage(Now, UserTime, SystemTime);
  if (Now.time_since_epoch().count() <= 0 || UserTime.count() ||
      SystemTime.count())
    return 4;

  int FD = open("NUL", O_RDWR);
  if (FD < 0 || Process::SafelyCloseFileDescriptor(FD) ||
      Process::SafelyCloseFileDescriptor(FD) != std::errc::bad_file_descriptor)
    return 5;
  if (Process::GetRandomNumber() == Process::GetRandomNumber())
    return 6;
  if (!checkWritableMemory())
    return 9;
  puts("LLVM DOS32 process information and writable buffers passed");

  // Closing input exercises the real descriptor repair path without losing
  // the stderr or stdout report if the check fails.
  if (close(STDIN_FILENO) || Process::FixupStandardFileDescriptors())
    return 7;
  char Byte;
  if (read(STDIN_FILENO, &Byte, 1) != 0)
    return 8;
  return 37;
}
