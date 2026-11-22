//===- Program.inc - DJGPP Program Implementation --------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/ScopeExit.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Support/Path.h"
#include <array>
#include <cerrno>
#include <cstdio>
#include <cstdlib>

// These DJGPP extensions are excluded by the headers in strict C++ modes.
#pragma push_macro("__STRICT_ANSI__")
#undef __STRICT_ANSI__
#include <fcntl.h>
#include <io.h>
#include <process.h>
#include <unistd.h>
#pragma pop_macro("__STRICT_ANSI__")

ProcessInfo::ProcessInfo() : Pid(InvalidPid), Process(0), ReturnCode(0) {}

ErrorOr<std::string> sys::findProgramByName(StringRef Name,
                                            ArrayRef<StringRef> Paths) {
  if (Name.empty())
    return std::make_error_code(std::errc::no_such_file_or_directory);
  if (Name.contains('/') || Name.contains('\\') ||
      (Name.size() > 1 && Name[1] == ':'))
    return Name.str();

  SmallVector<StringRef, 8> DefaultPaths;
  if (Paths.empty()) {
    DefaultPaths.push_back(".");
    if (const char *Path = std::getenv("PATH"))
      StringRef(Path).split(DefaultPaths, ';', -1, false);
    Paths = DefaultPaths;
  }

  constexpr StringRef DosExtensions[] = {".com", ".exe", ".bat", ""};
  constexpr StringRef ExactName[] = {""};
  ArrayRef<StringRef> Extensions = Name.contains('.')
                                       ? ArrayRef<StringRef>(ExactName)
                                       : ArrayRef<StringRef>(DosExtensions);
  for (StringRef Dir : Paths) {
    for (StringRef Extension : Extensions) {
      SmallString<128> Candidate(Dir);
      path::append(Candidate, path::Style::windows_backslash, Name);
      Candidate += Extension;
      if (!fs::is_regular_file(Candidate) || !fs::can_execute(Candidate))
        continue;
      if (std::error_code EC = fs::make_absolute(Candidate))
        return EC;
      return std::string(Candidate);
    }
  }
  return std::make_error_code(std::errc::no_such_file_or_directory);
}

static SmallVector<char *, 8>
makeSpawnVector(ArrayRef<StringRef> Values,
                SmallVectorImpl<std::string> &Storage) {
  Storage.reserve(Values.size());
  for (StringRef Value : Values)
    Storage.push_back(Value.str());
  SmallVector<char *, 8> Result;
  for (std::string &Value : Storage)
    Result.push_back(Value.data());
  Result.push_back(nullptr);
  return Result;
}

int sys::ExecuteAndWait(StringRef Program, ArrayRef<StringRef> Args,
                        std::optional<ArrayRef<StringRef>> Env,
                        ArrayRef<std::optional<StringRef>> Redirects,
                        unsigned SecondsToWait, unsigned MemoryLimit,
                        std::string *ErrMsg, bool *ExecutionFailed,
                        std::optional<ProcessStatistics> *ProcStat,
                        BitVector *AffinityMask) {
  assert(Redirects.empty() || Redirects.size() == 3);
  auto Fail = [&](std::errc Error) {
    if (ErrMsg)
      *ErrMsg = std::make_error_code(Error).message();
    if (ExecutionFailed)
      *ExecutionFailed = true;
    return -1;
  };
  if (ProcStat)
    ProcStat->reset();
  if (SecondsToWait || MemoryLimit || AffinityMask)
    return Fail(std::errc::function_not_supported);
  if (Program.empty() || Args.empty())
    return Fail(std::errc::invalid_argument);

  // spawn inherits DOS handles. Keep the parent's descriptors intact even if
  // a redirection or the spawn fails partway through.
  std::array<int, 3> Saved = {-1, -1, -1};
  auto Restore = scope_exit([&] {
    std::fflush(nullptr);
    for (int FD = 0; FD < 3; ++FD) {
      if (Saved[FD] >= 0) {
        ::dup2(Saved[FD], FD);
        ::close(Saved[FD]);
      }
    }
  });
  std::fflush(nullptr);
  for (unsigned FD = 0; FD < Redirects.size(); ++FD) {
    if (!Redirects[FD])
      continue;
    Saved[FD] = ::dup(FD);
    if (Saved[FD] < 0)
      return Fail(static_cast<std::errc>(errno));
    if (FD == 2 && Redirects[1] == Redirects[2]) {
      if (::dup2(1, 2) < 0)
        return Fail(static_cast<std::errc>(errno));
      continue;
    }
    std::string File = Redirects[FD]->empty() ? "NUL" : Redirects[FD]->str();
    int Flags = FD == 0 ? O_RDONLY : O_WRONLY | O_CREAT | O_TRUNC;
    int Opened = ::open(File.c_str(), Flags | O_BINARY, 0666);
    if (Opened < 0)
      return Fail(static_cast<std::errc>(errno));
    int Redirected = ::dup2(Opened, FD);
    int RedirectError = errno;
    ::close(Opened);
    if (Redirected < 0)
      return Fail(static_cast<std::errc>(RedirectError));
  }

  SmallVector<std::string, 8> ArgStorage, EnvStorage;
  auto Argv = makeSpawnVector(Args, ArgStorage);
  std::string Executable = Program.str();
  int Status;
  if (Env) {
    auto Envp = makeSpawnVector(*Env, EnvStorage);
    Status = ::spawnve(P_WAIT, Executable.c_str(), Argv.data(), Envp.data());
  } else {
    Status = ::spawnv(P_WAIT, Executable.c_str(), Argv.data());
  }
  if (Status < 0)
    return Fail(static_cast<std::errc>(errno));
  if (ExecutionFailed)
    *ExecutionFailed = false;
  if (ErrMsg)
    ErrMsg->clear();
  // DJGPP puts abnormal termination signals above the 8-bit DOS exit code.
  if (Status >> 8) {
    if (ErrMsg)
      *ErrMsg = "DOS child terminated abnormally";
    return -2;
  }
  return Status;
}

ProcessInfo sys::ExecuteNoWait(StringRef, ArrayRef<StringRef>,
                               std::optional<ArrayRef<StringRef>>,
                               ArrayRef<std::optional<StringRef>>, unsigned,
                               std::string *ErrMsg, bool *ExecutionFailed,
                               BitVector *, bool) {
  if (ErrMsg)
    *ErrMsg = "DOS does not support asynchronous process execution";
  if (ExecutionFailed)
    *ExecutionFailed = true;
  return ProcessInfo();
}

ProcessInfo sys::Wait(const ProcessInfo &, std::optional<unsigned>,
                      std::string *ErrMsg,
                      std::optional<ProcessStatistics> *ProcStat, bool) {
  if (ErrMsg)
    *ErrMsg = "DOS does not support waiting for an asynchronous child";
  if (ProcStat)
    ProcStat->reset();
  ProcessInfo Result;
  Result.ReturnCode = -1;
  return Result;
}

static std::error_code changeStreamMode(int FD, fs::OpenFlags Flags) {
  if (::setmode(FD, (Flags & fs::OF_Text) ? O_TEXT : O_BINARY) < 0)
    return std::error_code(errno, std::generic_category());
  return {};
}

std::error_code sys::ChangeStdinMode(fs::OpenFlags Flags) {
  return changeStreamMode(0, Flags);
}

std::error_code sys::ChangeStdoutMode(fs::OpenFlags Flags) {
  return changeStreamMode(1, Flags);
}

std::error_code sys::ChangeStdinToBinary() {
  return ChangeStdinMode(fs::OF_None);
}

std::error_code sys::ChangeStdoutToBinary() {
  return ChangeStdoutMode(fs::OF_None);
}

std::error_code sys::writeFileWithEncoding(StringRef FileName,
                                           StringRef Contents,
                                           WindowsEncodingMethod Encoding) {
  if (Encoding == WEM_UTF16)
    return std::make_error_code(std::errc::function_not_supported);
  std::error_code EC;
  raw_fd_ostream Out(FileName, EC, fs::OF_None);
  if (EC)
    return EC;
  Out << Contents;
  Out.close();
  EC = Out.error();
  Out.clear_error();
  return EC;
}

bool sys::commandLineFitsWithinSystemLimits(StringRef,
                                            ArrayRef<StringRef> Args) {
  // DJGPP programs can use longer commands through their private protocol.
  // Other DOS executables need the real-mode command tail, so allow room for
  // each argument's separator, quotes and escaped characters.
  size_t Space = 126;
  for (StringRef Arg : Args.empty() ? Args : Args.drop_front()) {
    if (Space < 3 || Arg.size() > Space - 3)
      return false;
    Space -= 3 + Arg.size();
    size_t Escapes = Arg.count('"') + Arg.count('\\');
    if (Escapes > Space)
      return false;
    Space -= Escapes;
  }
  return true;
}
