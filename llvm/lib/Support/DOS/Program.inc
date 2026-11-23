// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/ADT/STLExtras.h"
#include "llvm/Support/Errc.h"
#include <cerrno>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>

extern "C" int __llvm_libc_dos_exec_wait(const char *Path, const char *Tail);

namespace llvm::sys {
namespace {

constexpr size_t MaxCommandTail = 126;

// Quote arguments for the parser used by LLVM libc's DOS startup. Doubling
// runs of backslashes prevents the following quote from becoming an escape.
bool makeCommandTail(ArrayRef<StringRef> Args, std::string &Tail) {
  for (StringRef Arg : Args) {
    if (Arg.size() >= MaxCommandTail || Arg.contains('\r') ||
        Arg.contains('\0'))
      return false;
    Tail.push_back(' ');
    if (!Arg.empty() && Arg.find_first_of(" \t\"") == StringRef::npos) {
      Tail += Arg.str();
    } else {
      Tail.push_back('"');
      unsigned Slashes = 0;
      for (char C : Arg) {
        if (C == '\\') {
          ++Slashes;
          continue;
        }
        Tail.append(C == '"' ? 2 * Slashes + 1 : Slashes, '\\');
        Slashes = 0;
        Tail.push_back(C);
      }
      Tail.append(2 * Slashes, '\\');
      Tail.push_back('"');
    }
    if (Tail.size() > MaxCommandTail)
      return false;
  }
  return true;
}

void reportExecutionError(std::string *ErrMsg, bool *ExecutionFailed,
                          const char *Message) {
  if (ExecutionFailed)
    *ExecutionFailed = true;
  if (ErrMsg)
    *ErrMsg = Message;
}

} // namespace

ProcessInfo::ProcessInfo() : Pid(InvalidPid), Process(0), ReturnCode(0) {}

int ExecuteAndWait(StringRef Program, ArrayRef<StringRef> Args,
                   std::optional<ArrayRef<StringRef>> Env,
                   ArrayRef<std::optional<StringRef>> Redirects,
                   unsigned SecondsToWait, unsigned MemoryLimit,
                   std::string *ErrMsg, bool *ExecutionFailed,
                   std::optional<ProcessStatistics> *ProcStat,
                   BitVector *AffinityMask) {
  if (ProcStat)
    ProcStat->reset();
  if (Program.empty() || Program.contains('\0')) {
    reportExecutionError(ErrMsg, ExecutionFailed,
                         "invalid DOS executable path");
    return -1;
  }
  if (Env || SecondsToWait || MemoryLimit || AffinityMask ||
      llvm::any_of(Redirects,
                   [](const auto &Path) { return Path.has_value(); })) {
    reportExecutionError(ErrMsg, ExecutionFailed,
                         "unsupported DOS child options");
    return -1;
  }

  std::string Tail;
  if (!makeCommandTail(Args.empty() ? Args : Args.drop_front(), Tail)) {
    reportExecutionError(ErrMsg, ExecutionFailed, "invalid DOS command tail");
    return -1;
  }

  const int Result =
      __llvm_libc_dos_exec_wait(Program.str().c_str(), Tail.c_str());
  if (Result < 0) {
    reportExecutionError(ErrMsg, ExecutionFailed, std::strerror(errno));
    return -1;
  }
  if (ExecutionFailed)
    *ExecutionFailed = false;
  if ((Result >> 8) != 0) {
    if (ErrMsg)
      *ErrMsg = "DOS child terminated abnormally";
    return -2;
  }
  return Result & 0xff;
}

ProcessInfo ExecuteNoWait(StringRef, ArrayRef<StringRef>,
                          std::optional<ArrayRef<StringRef>>,
                          ArrayRef<std::optional<StringRef>>, unsigned,
                          std::string *ErrMsg, bool *ExecutionFailed,
                          BitVector *, bool) {
  reportExecutionError(ErrMsg, ExecutionFailed, "DOS EXEC is synchronous");
  ProcessInfo Result;
  Result.ReturnCode = -1;
  return Result;
}

ProcessInfo Wait(const ProcessInfo &, std::optional<unsigned>,
                 std::string *ErrMsg,
                 std::optional<ProcessStatistics> *ProcStat, bool) {
  if (ProcStat)
    ProcStat->reset();
  reportExecutionError(ErrMsg, nullptr, "DOS EXEC is synchronous");
  ProcessInfo Result;
  Result.ReturnCode = -1;
  return Result;
}

bool commandLineFitsWithinSystemLimits(StringRef, ArrayRef<StringRef> Args) {
  std::string Tail;
  return makeCommandTail(Args, Tail);
}

ErrorOr<std::string> findProgramByName(StringRef Name,
                                       ArrayRef<StringRef> Paths) {
  if (Name.empty())
    return errc::no_such_file_or_directory;
  if (Name.find_first_of("/\\:") != StringRef::npos)
    return Name.str();

  const bool HasExtension = Name.contains('.');
  auto FindInDirectory =
      [&](StringRef Directory) -> std::optional<std::string> {
    std::string Candidate;
    if (Directory.size() < 2 || Directory[1] != ':') {
      // The DOS current directory is a drive prefix plus a 64-byte path.
      char CurrentDirectory[3 + 64];
      if (!::getcwd(CurrentDirectory, sizeof(CurrentDirectory)))
        return std::nullopt;
      if (Directory.starts_with("\\") || Directory.starts_with("/")) {
        Candidate.assign(CurrentDirectory, 2);
      } else {
        Candidate = CurrentDirectory;
        if (!Directory.empty() && Candidate.back() != '\\')
          Candidate.push_back('\\');
      }
    }
    Candidate += Directory.str();
    if (!Candidate.empty() && Candidate.back() != ':' &&
        Candidate.back() != '\\' && Candidate.back() != '/')
      Candidate.push_back('\\');
    Candidate += Name.str();
    for (const char *Suffix : {"", ".COM", ".EXE"}) {
      if (HasExtension && *Suffix)
        break;
      std::string Path = Candidate + Suffix;
      const int FD = ::open(Path.c_str(), O_RDONLY);
      if (FD >= 0) {
        ::close(FD);
        return Path;
      }
    }
    return std::nullopt;
  };

  if (Paths.empty()) {
    if (auto Result = FindInDirectory(StringRef()))
      return std::move(*Result);
    StringRef Remaining = std::getenv("PATH");
    while (!Remaining.empty()) {
      auto [Directory, Rest] = Remaining.split(EnvPathSeparator);
      if (!Directory.empty())
        if (auto Result = FindInDirectory(Directory))
          return std::move(*Result);
      Remaining = Rest;
    }
  } else {
    for (StringRef Directory : Paths)
      if (auto Result = FindInDirectory(Directory))
        return std::move(*Result);
  }
  return errc::no_such_file_or_directory;
}

std::error_code ChangeStdinMode(fs::OpenFlags) { return {}; }
std::error_code ChangeStdoutMode(fs::OpenFlags) { return {}; }
std::error_code ChangeStdinToBinary() { return {}; }
std::error_code ChangeStdoutToBinary() { return {}; }

std::error_code writeFileWithEncoding(StringRef FileName, StringRef Contents,
                                      WindowsEncodingMethod) {
  const int FD =
      ::open(FileName.str().c_str(), O_WRONLY | O_CREAT | O_TRUNC, 0666);
  if (FD < 0)
    return {errno, std::generic_category()};
  std::error_code EC;
  while (!Contents.empty()) {
    const auto Count = ::write(FD, Contents.data(), Contents.size());
    if (Count <= 0) {
      EC = {Count == 0 ? EIO : errno, std::generic_category()};
      break;
    }
    Contents = Contents.drop_front(Count);
  }
  if (::close(FD) < 0 && !EC)
    EC = {errno, std::generic_category()};
  return EC;
}

} // namespace llvm::sys
