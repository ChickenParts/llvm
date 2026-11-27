// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/ADT/SmallString.h"
#include "llvm/Support/CrashRecoveryContext.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/Process.h"
#include "llvm/Support/Signals.h"
#include "llvm/Support/raw_ostream.h"

#include <cerrno>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <unistd.h>
#include <utility>

namespace fs = llvm::sys::fs;
namespace path = llvm::sys::path;

static int fail(int Code, const char *Where) {
  std::puts(Where);
  return Code;
}

static bool checkTrueName(const char *Input, const char *Expected) {
  llvm::SmallString<260> Actual;
  return !fs::real_path(Input, Actual) && Actual == Expected;
}

static bool is83(llvm::StringRef Name) {
  const size_t Dot = Name.find('.');
  return Dot != llvm::StringRef::npos && Dot > 0 && Dot <= 8 &&
         Name.size() - Dot - 1 <= 3 &&
         Name.find('.', Dot + 1) == llvm::StringRef::npos;
}

static bool fileContains(const char *Path, const char *Expected) {
  const int FD = ::open(Path, O_RDONLY);
  if (FD < 0)
    return false;
  const size_t Size = std::strlen(Expected);
  char Bytes[32] = {};
  const bool ReadExpected =
      Size < sizeof(Bytes) &&
      ::read(FD, Bytes, Size) == static_cast<ssize_t>(Size) &&
      std::memcmp(Bytes, Expected, Size) == 0;
  char Extra = 0;
  const bool AtEOF = ::read(FD, &Extra, 1) == 0;
  return ::close(FD) == 0 && ReadExpected && AtEOF;
}

static int checkLongNames(bool ExpectLFN) {
  const char *LongControl = "DeepName Control.txt";
  const char *ShortControl = "DEEPNA~1.TXT";
  fs::file_status LongStatus, ShortStatus;
  std::error_code LongStatusError = fs::status(LongControl, LongStatus);
  if (ExpectLFN) {
    if (LongStatusError || !fs::is_regular_file(LongStatus))
      return fail(48, "lfn-control-status");
    if (fs::status(ShortControl, ShortStatus) ||
        !fs::equivalent(LongStatus, ShortStatus))
      return fail(49, "lfn-control-alias");

    llvm::SmallString<260> Canonical;
    if (fs::real_path(LongControl, Canonical) ||
        !path::filename(Canonical).equals_insensitive(LongControl))
      return fail(50, "lfn-control-canonical-name");
  } else if (LongStatusError != std::errc::no_such_file_or_directory) {
    return fail(51, "plain-host-long-name-status");
  } else {
    const int LongFD = ::open(LongControl, O_RDONLY);
    if (LongFD >= 0) {
      ::close(LongFD);
      return fail(51, "plain-host-long-name-opened");
    }
    if (errno != ENOENT)
      return fail(51, "plain-host-long-name-open-error");
  }

  const char *ReadPath = ExpectLFN ? LongControl : ShortControl;
  int ControlFD = ::open(ReadPath, O_RDONLY);
  if (ControlFD < 0)
    return fail(52, "lfn-control-open");
  char ControlBytes[2] = {};
  const bool ReadControl =
      ::read(ControlFD, ControlBytes, sizeof(ControlBytes)) ==
          static_cast<ssize_t>(sizeof(ControlBytes)) &&
      ControlBytes[0] == 'Y' && ControlBytes[1] == '\n';
  if (::close(ControlFD) != 0 || !ReadControl)
    return fail(53, "lfn-control-bytes");

  if (!ExpectLFN)
    return 0;

  if (fs::create_directory("FS_LFN", false))
    return fail(54, "lfn-mkdir");
  const char *Alpha = "FS_LFN\\Shared Stem Alpha.txt";
  const char *Beta = "FS_LFN\\Shared Stem Beta.txt";
  const char *Renamed = "FS_LFN\\Shared Stem Alpha Renamed.txt";
  for (const auto &File :
       {std::pair<const char *, const char *>{Alpha, "alpha"},
        {Beta, "beta"}}) {
    int FD = ::open(File.first, O_CREAT | O_EXCL | O_WRONLY, 0666);
    if (FD < 0)
      return fail(55, "lfn-create");
    const size_t Size = std::strlen(File.second);
    const bool Wrote =
        ::write(FD, File.second, Size) == static_cast<ssize_t>(Size);
    if (::close(FD) != 0 || !Wrote)
      return fail(56, "lfn-write");
  }

  fs::file_status AlphaStatus, BetaStatus;
  if (fs::status(Alpha, AlphaStatus) || fs::status(Beta, BetaStatus) ||
      !fs::is_regular_file(AlphaStatus) || !fs::is_regular_file(BetaStatus) ||
      AlphaStatus.getSize() != 5 || BetaStatus.getSize() != 4 ||
      fs::equivalent(AlphaStatus, BetaStatus))
    return fail(57, "lfn-status-identities");
  if (!fileContains(Alpha, "alpha") || !fileContains(Beta, "beta"))
    return fail(57, "lfn-file-bytes");

  llvm::SmallString<260> AlphaCanonical, BetaCanonical;
  if (fs::real_path(Alpha, AlphaCanonical) ||
      fs::real_path(Beta, BetaCanonical) ||
      !path::filename(AlphaCanonical)
           .equals_insensitive("Shared Stem Alpha.txt") ||
      !path::filename(BetaCanonical).equals_insensitive("Shared Stem Beta.txt"))
    return fail(58, "lfn-canonical-names");

  if (fs::rename(Alpha, Renamed))
    return fail(59, "lfn-rename");
  if (fs::status(Alpha, AlphaStatus) != std::errc::no_such_file_or_directory ||
      fs::status(Renamed, AlphaStatus) || AlphaStatus.getSize() != 5 ||
      !fileContains(Renamed, "alpha"))
    return fail(60, "lfn-renamed-status");

  {
    std::error_code EC;
    fs::directory_iterator It("FS_LFN", EC), End;
    if (EC || It == End)
      return fail(61, "lfn-iterator-open");
    {
      fs::directory_iterator Copy = It;
      if (Copy == End)
        return fail(61, "lfn-iterator-copy");
    }

    unsigned Entries = 0;
    bool SawBeta = false, SawRenamed = false;
    while (It != End) {
      llvm::StringRef Name = path::filename(It->path());
      SawBeta |= Name == "Shared Stem Beta.txt";
      SawRenamed |= Name == "Shared Stem Alpha Renamed.txt";
      if (Name != "Shared Stem Beta.txt" &&
          Name != "Shared Stem Alpha Renamed.txt")
        return fail(62, "lfn-iterator-name-truncated");
      ++Entries;
      It.increment(EC);
      if (EC)
        return fail(63, "lfn-iterator-next");
    }
    if (Entries != 2 || !SawBeta || !SawRenamed)
      return fail(64, "lfn-iterator-entries");
  }

  for (unsigned I = 0; I != 8; ++I) {
    std::error_code EC;
    {
      fs::directory_iterator Early("FS_LFN", EC), End;
      if (EC || Early == End)
        return fail(65, "lfn-iterator-early-open");
      fs::directory_iterator Copy = Early;
      if (Copy == End)
        return fail(65, "lfn-iterator-early-copy");
    }
  }

  if (fs::remove(Renamed) || fs::remove(Beta) || fs::remove("FS_LFN"))
    return fail(66, "lfn-cleanup");
  return 0;
}

int main(int Argc, char **Argv) {
  const bool ExpectLFN = Argc == 2 && std::strcmp(Argv[1], "LFN") == 0;
  if (Argc > 2 || (Argc == 2 && !ExpectLFN))
    return fail(67, "usage");

  llvm::SmallString<128> Root;
  if (std::error_code EC = fs::current_path(Root))
    return fail(1, "initial-cwd");
  if (Root.size() < 3 || Root[1] != ':')
    return fail(2, "drive-cwd");
  if (const int Result = checkLongNames(ExpectLFN))
    return Result;

  if (std::error_code EC = fs::create_directory("FS_TEST", false))
    return fail(3, "mkdir");
  int FD = ::open("FS_TEST\\PAYLOAD.TXT", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (FD < 0)
    return fail(4, "open-write");
  const char Payload[] = "DOS native filesystem read write";
  if (::write(FD, Payload, sizeof(Payload) - 1) != sizeof(Payload) - 1)
    return fail(5, "write");
  if (::lseek(FD, 0, SEEK_SET) != 0)
    return fail(6, "seek");
  char Readback[sizeof(Payload)] = {};
  if (::read(FD, Readback, sizeof(Payload) - 1) != sizeof(Payload) - 1 ||
      std::memcmp(Readback, Payload, sizeof(Payload) - 1) != 0)
    return fail(7, "readback");
  auto AtEOF = fs::readNativeFile(FD, Readback);
  if (!AtEOF) {
    llvm::consumeError(AtEOF.takeError());
    return fail(43, "native-read-eof-error");
  }
  if (*AtEOF != 0)
    return fail(43, "native-read-eof");
  auto Slice = fs::readNativeFileSlice(FD, Readback, 4);
  if (!Slice) {
    llvm::consumeError(Slice.takeError());
    return fail(44, "native-read-slice-error");
  }
  if (*Slice != sizeof(Payload) - 5 ||
      std::memcmp(Readback, Payload + 4, *Slice) != 0)
    return fail(44, "native-read-slice");
  if (::close(FD) != 0)
    return fail(8, "close-write");

  FD = ::open("FS_TEST\\SECOND.DAT", O_CREAT | O_TRUNC | O_RDWR, 0666);
  if (FD < 0)
    return fail(9, "open-second");
  const char Second[] = "second";
  if (::write(FD, Second, sizeof(Second) - 1) != sizeof(Second) - 1 ||
      ::close(FD) != 0)
    return fail(10, "write-second");

  if (std::error_code EC = fs::set_current_path("FS_TEST"))
    return fail(11, "chdir-in");
  llvm::SmallString<128> Inside;
  std::error_code CwdError = fs::current_path(Inside);
  if (CwdError || path::filename(Inside) != "FS_TEST")
    return fail(12, "cwd-inside");

  llvm::SmallString<256> Expected(Root);
  path::append(Expected, "FS_TEST");
  path::append(Expected, "PAYLOAD.TXT");
  for (char &C : Expected)
    if (C >= 'a' && C <= 'z')
      C = static_cast<char>(C - 'a' + 'A');
  if (!checkTrueName("A:PAYLOAD.TXT", Expected.c_str()))
    return fail(13, "truename-drive-relative");
  if (!checkTrueName("\\FS_TEST\\PAYLOAD.TXT", Expected.c_str()))
    return fail(14, "truename-root-relative");
  if (!checkTrueName("a:\\fs_test\\payload.txt", Expected.c_str()))
    return fail(15, "truename-case-alias");

  llvm::SmallString<128> TempOne, TempTwo;
  for (auto *Temp : {&TempOne, &TempTwo}) {
    if (fs::createTemporaryFile("realistically-long-source", "obj", *Temp) ||
        !is83(path::filename(*Temp)) || path::extension(*Temp) != ".obj")
      return fail(45, "temporary-short-name");
  }
  if (TempOne == TempTwo || fs::remove(TempOne) || fs::remove(TempTwo))
    return fail(46, "temporary-distinct-files");

  llvm::SmallString<128> OutputTemp;
  if (fs::createUniqueFile("a:payload.o.tmp%%%%%%%", OutputTemp) ||
      !is83(path::filename(OutputTemp)) ||
      path::extension(OutputTemp) != ".tmp" || fs::remove(OutputTemp))
    return fail(47, "temporary-output-model");

  std::error_code EC1, EC2;
  fs::directory_iterator It1(".", EC1), It2(".", EC2), End;
  if (EC1 || EC2 || It1 == End || It2 == End)
    return fail(16, "iterator-open");
  unsigned Entries = 0;
  while (It1 != End || It2 != End) {
    if (It1 == End || It2 == End)
      return fail(17, "iterator-count-mismatch");
    llvm::StringRef Name1 = path::filename(It1->path());
    llvm::StringRef Name2 = path::filename(It2->path());
    if (Name1 != Name2 || !is83(Name1))
      return fail(18, "iterator-83-or-state");
    if (Name1 != "PAYLOAD.TXT" && Name1 != "SECOND.DAT")
      return fail(19, "iterator-name");
    ++Entries;
    It1.increment(EC1);
    It2.increment(EC2);
    if (EC1 || EC2)
      return fail(20, "iterator-next");
  }
  if (Entries != 2)
    return fail(21, "iterator-total");

  fs::file_status PathOne, PathAlias, PathTwo;
  if (fs::status("PAYLOAD.TXT", PathOne) ||
      fs::status("a:\\fs_test\\payload.txt", PathAlias) ||
      fs::status("SECOND.DAT", PathTwo))
    return fail(22, "path-status");
  if (!fs::equivalent(PathOne, PathAlias) || fs::equivalent(PathOne, PathTwo))
    return fail(23, "path-identities");

  const int FirstFD = ::open("PAYLOAD.TXT", O_RDONLY);
  const int SecondFD = ::open("SECOND.DAT", O_RDONLY);
  if (FirstFD < 0 || SecondFD < 0 || FirstFD == SecondFD)
    return fail(24, "open-identities");
  fs::file_status FDOne, FDTwo;
  if (fs::status(FirstFD, FDOne) || fs::status(SecondFD, FDTwo))
    return fail(25, "fd-status");
  if (!fs::equivalent(FDOne, PathOne) || !fs::equivalent(FDTwo, PathTwo))
    return fail(26, "fd-path-identities");
  if (::close(FirstFD) != 0)
    return fail(27, "close-first-fd");
  const int ReusedFD = ::open("SECOND.DAT", O_RDONLY);
  if (ReusedFD != FirstFD)
    return fail(28, "fd-reuse");
  fs::file_status ReusedStatus;
  if (fs::status(ReusedFD, ReusedStatus) ||
      !fs::equivalent(ReusedStatus, PathTwo))
    return fail(29, "fd-reuse-identity");
  if (::close(SecondFD) != 0 || ::close(ReusedFD) != 0)
    return fail(30, "close-fds");

  if (std::error_code EC = fs::set_current_path(".."))
    return fail(31, "chdir-out");
  llvm::SmallString<128> BackAtRoot;
  CwdError = fs::current_path(BackAtRoot);
  if (CwdError || BackAtRoot != Root)
    return fail(32, "cwd-restored");
  if (std::error_code EC = fs::remove("FS_TEST\\PAYLOAD.TXT"))
    return fail(33, "remove-payload");
  if (std::error_code EC = fs::remove("FS_TEST\\SECOND.DAT"))
    return fail(34, "remove-second");
  if (std::error_code EC = fs::remove("FS_TEST"))
    return fail(35, "remove-directory");

  for (const char *Name : {"DELETE.TMP", "KEEP.TMP"}) {
    if (llvm::sys::RemoveFileOnSignal(Name))
      return fail(38, "register-cleanup");
    int File = ::open(Name, O_CREAT | O_EXCL | O_WRONLY, 0666);
    if (File < 0 || ::close(File) != 0)
      return fail(38, "register-cleanup");
  }
  llvm::sys::DontRemoveFileOnSignal("a:keep.tmp");
  llvm::sys::RunInterruptHandlers();
  if (fs::exists("DELETE.TMP") || !fs::exists("KEEP.TMP") ||
      fs::remove("KEEP.TMP"))
    return fail(39, "dispatch-cleanup");
  llvm::sys::RunInterruptHandlers();
  int Calls = 0;
  llvm::sys::AddSignalHandler(
      [](void *Cookie) { ++*static_cast<int *>(Cookie); }, &Calls);
  llvm::CrashRecoveryContext::Enable();
  {
    llvm::CrashRecoveryContext Context;
    Context.DumpStackAndCleanupOnFailure = true;
    if (Context.RunSafely([] { llvm::sys::Process::Exit(173, true); }) ||
        Context.RetCode != 173 || llvm::CrashRecoveryContext::isCrash(173))
      return fail(40, "explicit-exit-recovery");
  }
  llvm::CrashRecoveryContext::Disable();
  llvm::sys::RunSignalHandlers();
  if (Calls != 1)
    return fail(41, "cleanup-callback");
  std::string Trace;
  llvm::raw_string_ostream TraceOS(Trace);
  llvm::sys::PrintStackTrace(TraceOS, 1);
  if (Trace.rfind("#0 0x", 0) != 0)
    return fail(42, "unwind-backtrace");
  std::puts("PASS DOS filesystem and interrupt cleanup");
  return 37;
}
