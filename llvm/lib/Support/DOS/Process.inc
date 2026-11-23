//===- DOS/Process.inc - DOS32 process information --------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/Hashing.h"
#include "llvm/Support/MathExtras.h"
#include <cerrno>
#include <fcntl.h>
#include <random>
#include <sys/stat.h>
#include <unistd.h>

extern "C" int __llvm_libc_dos_get_psp();

Process::Pid Process::getProcessId() { return __llvm_libc_dos_get_psp(); }

Expected<unsigned> Process::getPageSize() {
  // DPMI 0.9 function 0604h returns the page size in BX:CX.
  unsigned Function = 0x0604;
  unsigned High = 0, Low = 0;
  unsigned char Failed;
  asm volatile("int $0x31; setc %0"
               : "=qm"(Failed), "+a"(Function), "+b"(High), "+c"(Low)
               :
               : "cc");
  unsigned Size = (High << 16) | (Low & 0xffff);
  if (Failed || !isPowerOf2_32(Size))
    return errorCodeToError(
        std::make_error_code(std::errc::operation_not_supported));
  return Size;
}

// The current DOS32 allocator does not expose usage statistics.
size_t Process::GetMallocUsage() { return 0; }

void Process::GetTimeUsage(TimePoint<> &Elapsed,
                           std::chrono::nanoseconds &UserTime,
                           std::chrono::nanoseconds &SystemTime) {
  Elapsed = std::chrono::system_clock::now();
  UserTime = SystemTime = std::chrono::nanoseconds::zero();
}

void Process::PreventCoreFiles() { coreFilesPrevented = true; }

std::optional<std::string> Process::GetEnv(StringRef Name) {
  if (const char *Value = ::getenv(Name.str().c_str()))
    return std::string(Value);
  return std::nullopt;
}

std::error_code Process::FixupStandardFileDescriptors() {
  for (int FD : {STDIN_FILENO, STDOUT_FILENO, STDERR_FILENO}) {
    struct stat Status;
    if (::fstat(FD, &Status) == 0)
      continue;
    if (errno != EBADF)
      return errnoAsErrorCode();

    // DOS assigns the lowest available handle to new opens.
    int NullFD = ::open("NUL", O_RDWR);
    if (NullFD < 0)
      return errnoAsErrorCode();
    if (NullFD != FD) {
      ::close(NullFD);
      return std::make_error_code(std::errc::bad_file_descriptor);
    }
  }
  return {};
}

std::error_code Process::SafelyCloseFileDescriptor(int FD) {
  return ::close(FD) < 0 ? errnoAsErrorCode() : std::error_code();
}

bool Process::FileDescriptorIsDisplayed(int FD) { return ::isatty(FD) == 1; }
bool Process::StandardInIsUserInput() {
  return FileDescriptorIsDisplayed(STDIN_FILENO);
}
bool Process::StandardOutIsDisplayed() {
  return FileDescriptorIsDisplayed(STDOUT_FILENO);
}
bool Process::StandardErrIsDisplayed() {
  return FileDescriptorIsDisplayed(STDERR_FILENO);
}

unsigned Process::StandardOutColumns() { return 0; }
unsigned Process::StandardErrColumns() { return 0; }

// DOS consoles need an ANSI driver to interpret escape sequences.
bool Process::FileDescriptorHasColors(int) { return false; }
bool Process::StandardOutHasColors() {
  return FileDescriptorHasColors(STDOUT_FILENO);
}
bool Process::StandardErrHasColors() {
  return FileDescriptorHasColors(STDERR_FILENO);
}
void Process::UseANSIEscapeCodes(bool) {}
bool Process::ColorNeedsFlush() { return false; }
const char *Process::OutputColor(char Code, bool Bold, bool Background) {
  return colorcodes[Background ? 1 : 0][Bold ? 1 : 0][Code & 15];
}
const char *Process::OutputBold(bool) { return "\033[1m"; }
const char *Process::OutputReverse() { return "\033[7m"; }
const char *Process::ResetColor() { return "\033[0m"; }

unsigned Process::GetRandomNumber() {
  static std::minstd_rand Generator(static_cast<unsigned>(hash_combine(
      std::chrono::system_clock::now().time_since_epoch().count(),
      getProcessId())));
  return Generator();
}

[[noreturn]] void Process::ExitNoCleanup(int RetCode) { ::_Exit(RetCode); }
