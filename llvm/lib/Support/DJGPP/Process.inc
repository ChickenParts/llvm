//===- DJGPP/Process.inc - DJGPP Process Implementation --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <unistd.h>

Process::Pid Process::getProcessId() { return Pid(::getpid()); }

Expected<unsigned> Process::getPageSize() {
  int PageSize = ::getpagesize();
  if (PageSize <= 0)
    return errorCodeToError(
        std::make_error_code(std::errc::operation_not_supported));
  return static_cast<unsigned>(PageSize);
}

size_t Process::GetMallocUsage() {
  // DJGPP does not expose a reliable process-wide malloc usage query.
  return 0;
}

void Process::GetTimeUsage(TimePoint<> &elapsed,
                           std::chrono::nanoseconds &user_time,
                           std::chrono::nanoseconds &sys_time) {
  elapsed = std::chrono::system_clock::now();
  user_time = std::chrono::nanoseconds::zero();
  sys_time = std::chrono::nanoseconds::zero();
}

void Process::PreventCoreFiles() { coreFilesPrevented = true; }

std::optional<std::string> Process::GetEnv(StringRef Name) {
  std::string NameString = Name.str();
  if (const char *Value = ::getenv(NameString.c_str()))
    return std::string(Value);
  return std::nullopt;
}

std::error_code Process::FixupStandardFileDescriptors() {
  // The DJGPP runtime initializes stdin, stdout and stderr to DOS devices.
  return std::error_code();
}

std::error_code Process::SafelyCloseFileDescriptor(int FD) {
  if (::close(FD) < 0)
    return errnoAsErrorCode();
  return std::error_code();
}

bool Process::StandardInIsUserInput() { return FileDescriptorIsDisplayed(0); }

bool Process::StandardOutIsDisplayed() { return FileDescriptorIsDisplayed(1); }

bool Process::StandardErrIsDisplayed() { return FileDescriptorIsDisplayed(2); }

bool Process::FileDescriptorIsDisplayed(int FD) {
#if defined(HAVE_ISATTY) && HAVE_ISATTY
  return ::isatty(FD) != 0;
#else
  return false;
#endif
}

static unsigned getColumnsFromEnvironment(int FD) {
  if (!Process::FileDescriptorIsDisplayed(FD))
    return 0;
  if (const char *Columns = ::getenv("COLUMNS")) {
    int Value = std::atoi(Columns);
    if (Value > 0)
      return static_cast<unsigned>(Value);
  }
  return 0;
}

unsigned Process::StandardOutColumns() { return getColumnsFromEnvironment(1); }

unsigned Process::StandardErrColumns() { return getColumnsFromEnvironment(2); }

bool Process::FileDescriptorHasColors(int FD) {
  if (!FileDescriptorIsDisplayed(FD))
    return false;
  const char *Term = ::getenv("TERM");
  if (!Term)
    return false;
  StringRef TermName(Term);
  return TermName == "ansi" || TermName == "color" ||
         TermName.starts_with("xterm") || TermName.starts_with("screen") ||
         TermName.ends_with("color");
}

bool Process::StandardOutHasColors() { return FileDescriptorHasColors(1); }

bool Process::StandardErrHasColors() { return FileDescriptorHasColors(2); }

void Process::UseANSIEscapeCodes(bool /*enable*/) {
  // ANSI output is selected conservatively from the TERM environment variable.
}

bool Process::ColorNeedsFlush() { return false; }

const char *Process::OutputColor(char Code, bool Bold, bool Background) {
  return colorcodes[Background ? 1 : 0][Bold ? 1 : 0][Code & 15];
}

const char *Process::OutputBold(bool /*Background*/) { return "\033[1m"; }

const char *Process::OutputReverse() { return "\033[7m"; }

const char *Process::ResetColor() { return "\033[0m"; }

static unsigned getRandomNumberSeed() {
  const auto Now =
      std::chrono::high_resolution_clock::now().time_since_epoch().count();
  return static_cast<unsigned>(Now ^ (Now >> 32) ^ ::getpid());
}

unsigned Process::GetRandomNumber() {
  static const int Seeded =
      (static_cast<void>(::srand(getRandomNumberSeed())), 0);
  (void)Seeded;
  return static_cast<unsigned>(::rand());
}

[[noreturn]] void Process::ExitNoCleanup(int RetCode) { ::_exit(RetCode); }
