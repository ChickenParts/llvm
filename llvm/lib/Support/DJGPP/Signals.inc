//===- DJGPP/Signals.inc - DJGPP Signal Implementation --------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/Support/ExitCodes.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/Mutex.h"
#include "llvm/Support/Process.h"
#include "llvm/Support/raw_ostream.h"

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <signal.h>
#include <vector>

namespace {

using SignalFunction = void (*)();
using PreviousSignalFunction = void (*)(int);

struct SavedSignal {
  int Number;
  PreviousSignalFunction Previous;
};

static std::vector<SavedSignal> SavedSignals;
static std::atomic<SignalFunction> InterruptFunction = nullptr;
static std::atomic<SignalFunction> InfoSignalFunction = nullptr;
static std::atomic<SignalFunction> OneShotPipeSignalFunction = nullptr;
static bool HandlersRegistered = false;
static bool NeedsPOSIXUtilitySignalHandling = false;

static char InvalidPathSentinel[] = "\01\02\03\04";

// File registration happens outside a signal handler. Removal can happen
// asynchronously, so keep nodes and path storage alive while the handler walks
// the list, following the same ownership protocol as the Unix implementation.
class FileToRemoveList {
  std::atomic<char *> Filename = nullptr;
  std::atomic<FileToRemoveList *> Next = nullptr;

  FileToRemoveList() = default;
  explicit FileToRemoveList(char *Filename) : Filename(Filename) {}

public:
  ~FileToRemoveList() {
    if (FileToRemoveList *N = Next.exchange(nullptr))
      delete N;
    if (char *F = Filename.exchange(nullptr))
      if (F != InvalidPathSentinel)
        free(F);
  }

  static void insert(std::atomic<FileToRemoveList *> &Head,
                     const std::string &Name) {
    char *NewFilename = strdup(Name.c_str());
    std::atomic<FileToRemoveList *> *InsertionPoint = &Head;
    for (FileToRemoveList *Current = Head.load(); Current;
         Current = Current->Next.load()) {
      char *Empty = nullptr;
      if (Current->Filename.compare_exchange_strong(Empty, NewFilename))
        return;
      InsertionPoint = &Current->Next;
    }

    FileToRemoveList *NewNode = new FileToRemoveList(NewFilename);
    FileToRemoveList *OldNext = nullptr;
    while (!InsertionPoint->compare_exchange_strong(OldNext, NewNode)) {
      InsertionPoint = &OldNext->Next;
      OldNext = nullptr;
    }
  }

  static void erase(std::atomic<FileToRemoveList *> &Head,
                    const std::string &Name) {
    static ManagedStatic<sys::SmartMutex<true>> Lock;
    sys::SmartScopedLock<true> Writer(*Lock);

    for (FileToRemoveList *Current = Head.load(); Current;
         Current = Current->Next.load()) {
      char *OldFilename = Current->Filename.load();
      if (!OldFilename || OldFilename == InvalidPathSentinel ||
          Name != OldFilename)
        continue;
      char *Expected = OldFilename;
      while (!Current->Filename.compare_exchange_strong(Expected, nullptr)) {
        if (Expected == nullptr || Expected == InvalidPathSentinel)
          break;
      }
      if (Expected == OldFilename)
        free(OldFilename);
    }
  }

  static void removeFile(char *Path) {
    struct stat Status;
    if (::stat(Path, &Status) != 0 || !S_ISREG(Status.st_mode))
      return;
    (void)::unlink(Path);
  }

  static void removeAllFiles(std::atomic<FileToRemoveList *> &Head) {
    FileToRemoveList *OldHead = Head.exchange(nullptr);
    for (FileToRemoveList *Current = OldHead; Current;
         Current = Current->Next.load()) {
      char *Path = Current->Filename.exchange(InvalidPathSentinel);
      if (!Path) {
        Current->Filename.exchange(nullptr);
      } else if (Path != InvalidPathSentinel) {
        removeFile(Path);
        Current->Filename.exchange(Path);
      }
    }
    Head.exchange(OldHead);
  }
};

static std::atomic<FileToRemoveList *> FilesToRemove = nullptr;

struct FilesToRemoveCleanup {
  ~FilesToRemoveCleanup() {
    if (FileToRemoveList *Head = FilesToRemove.exchange(nullptr))
      delete Head;
  }
};

static void handleSignal(int Signal);

static void registerSignal(int Signal) {
  for (const SavedSignal &Saved : SavedSignals)
    if (Saved.Number == Signal)
      return;

  PreviousSignalFunction Previous = ::signal(Signal, handleSignal);
  if (Previous != SIG_ERR)
    SavedSignals.push_back({Signal, Previous});
}

static void registerHandlers(bool NeedsPOSIX = false) {
  if (HandlersRegistered)
    return;
  HandlersRegistered = true;
  NeedsPOSIXUtilitySignalHandling = NeedsPOSIX;

  registerSignal(SIGINT);
  registerSignal(SIGHUP);
  registerSignal(SIGTERM);
  registerSignal(SIGUSR2);
  registerSignal(SIGABRT);
  registerSignal(SIGFPE);
  registerSignal(SIGILL);
  registerSignal(SIGSEGV);
#ifdef SIGTRAP
  registerSignal(SIGTRAP);
#endif
#ifdef SIGQUIT
  registerSignal(SIGQUIT);
#endif
  registerSignal(SIGUSR1);
  if (OneShotPipeSignalFunction.load())
    registerSignal(SIGPIPE);
}

static void removeFilesToRemove() {
  FileToRemoveList::removeAllFiles(FilesToRemove);
}

static void handleSignal(int Signal) {
  if (Signal == SIGUSR1) {
    if (SignalFunction Function = InfoSignalFunction.load())
      Function();
    if (NeedsPOSIXUtilitySignalHandling)
      goto reraise;
    (void)::signal(Signal, handleSignal);
    return;
  }

  removeFilesToRemove();

  if (Signal == SIGINT || Signal == SIGHUP || Signal == SIGTERM ||
      Signal == SIGUSR2) {
    SignalFunction Function = InterruptFunction.exchange(nullptr);
    if (!Function)
      goto reraise;
    if (!NeedsPOSIXUtilitySignalHandling) {
      (void)::signal(Signal, SIG_DFL);
      Function();
      return;
    }
    Function();
    goto reraise;
  }

  if (Signal == SIGPIPE) {
    SignalFunction Function = OneShotPipeSignalFunction.exchange(nullptr);
    if (!Function)
      goto reraise;
    if (!NeedsPOSIXUtilitySignalHandling) {
      (void)::signal(Signal, SIG_DFL);
      Function();
      return;
    }
    Function();
    goto reraise;
  }

  llvm::sys::RunSignalHandlers();
reraise:
  (void)::signal(Signal, SIG_DFL);
  (void)::raise(Signal);
}

static void printStackTraceSignalHandler(void *) {
  llvm::sys::PrintStackTrace(llvm::errs());
}

} // namespace

void llvm::sys::RunInterruptHandlers() {
  removeFilesToRemove();
  llvm::sys::RunSignalHandlers();
}

bool llvm::sys::RemoveFileOnSignal(StringRef Filename, std::string *ErrMsg) {
  (void)ErrMsg;
  static ManagedStatic<FilesToRemoveCleanup> Cleanup;
  *Cleanup;
  FileToRemoveList::insert(FilesToRemove, Filename.str());
  registerHandlers();
  return false;
}

void llvm::sys::DontRemoveFileOnSignal(StringRef Filename) {
  FileToRemoveList::erase(FilesToRemove, Filename.str());
}

void llvm::sys::AddSignalHandler(sys::SignalHandlerCallback FnPtr, void *Cookie,
                                 bool NeedsPOSIXUtilitySignalHandling) {
  insertSignalHandler(FnPtr, Cookie);
  registerHandlers(NeedsPOSIXUtilitySignalHandling);
}

void llvm::sys::SetInterruptFunction(void (*Function)()) {
  InterruptFunction.store(Function);
  registerHandlers();
}

void llvm::sys::SetInfoSignalFunction(void (*Function)()) {
  InfoSignalFunction.store(Function);
  if (Function)
    registerSignal(SIGUSR1);
}

void llvm::sys::SetOneShotPipeSignalFunction(void (*Function)()) {
  OneShotPipeSignalFunction.store(Function);
  if (Function)
    registerSignal(SIGPIPE);
}

void llvm::sys::DefaultOneShotPipeSignalHandler() {
  llvm::sys::Process::Exit(EX_IOERR, /*NoCleanup=*/true);
}

void llvm::sys::CleanupOnSignal(uintptr_t /*Context*/) {
  removeFilesToRemove();
  llvm::sys::RunSignalHandlers();
}

void llvm::sys::unregisterHandlers() {
  for (const SavedSignal &Saved : SavedSignals) {
    struct sigaction Current;
    if (::sigaction(Saved.Number, nullptr, &Current) == 0 &&
        Current.sa_handler == handleSignal)
      (void)::signal(Saved.Number, Saved.Previous);
  }
  SavedSignals.clear();
  HandlersRegistered = false;
}

void llvm::sys::PrintStackTraceOnErrorSignal(StringRef /*Argv0*/,
                                             bool /*DisableCrashReporting*/) {
  AddSignalHandler(printStackTraceSignalHandler, nullptr);
}

void llvm::sys::DisableSystemDialogsOnCrash() {}

void llvm::sys::PrintStackTrace(raw_ostream &OS, int /*Depth*/) {
  OS << "Stack traces are unavailable on DJGPP.\n";
}

static bool findModulesAndOffsets(void **, int, const char **, intptr_t *,
                                  const char *, StringSaver &) {
  return false;
}

static bool printMarkupContext(raw_ostream &, const char *) { return false; }
