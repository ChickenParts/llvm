// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/ADT/STLExtras.h"
#include "llvm/Support/ExitCodes.h"
#include "llvm/Support/Process.h"
#include "llvm/Support/Windows/WindowsSupport.h"
#include <mutex>

namespace {
std::mutex CleanupMutex;
SmallVector<std::string, 4> FilesToRemove;
std::atomic<void (*)()> InterruptFunction(nullptr);
std::atomic<void (*)()> PipeFunction(nullptr);

std::error_code cleanupPath(StringRef Filename, SmallVectorImpl<char> &Path) {
  auto BypassSandbox = sys::sandbox::scopedDisable();
  Path.assign(Filename.begin(), Filename.end());
  return sys::fs::make_absolute(Path);
}

BOOL WINAPI consoleHandler(DWORD) {
  sys::RunInterruptHandlers();
  if (auto Handler = InterruptFunction.exchange(nullptr)) {
    Handler();
    return TRUE;
  }
  return FALSE;
}

void registerHandler() {
  static const BOOL Registered = ::SetConsoleCtrlHandler(consoleHandler, TRUE);
  (void)Registered;
}
}

bool sys::RemoveFileOnSignal(StringRef Filename, std::string *ErrMsg) {
  SmallString<128> Path;
  if (auto EC = cleanupPath(Filename, Path)) {
    if (ErrMsg)
      *ErrMsg = EC.message();
    return true;
  }
  registerHandler();
  std::lock_guard<std::mutex> Guard(CleanupMutex);
  if (!llvm::is_contained(FilesToRemove, Path.str()))
    FilesToRemove.push_back(Path.str().str());
  return false;
}

void sys::DontRemoveFileOnSignal(StringRef Filename) {
  SmallString<128> Path;
  if (cleanupPath(Filename, Path))
    return;
  std::lock_guard<std::mutex> Guard(CleanupMutex);
  auto It = llvm::find(FilesToRemove, Path.str());
  if (It != FilesToRemove.end())
    FilesToRemove.erase(It);
}

void sys::RunInterruptHandlers() {
  auto BypassSandbox = sys::sandbox::scopedDisable();
  SmallVector<std::string, 4> Files;
  {
    std::lock_guard<std::mutex> Guard(CleanupMutex);
    Files.swap(FilesToRemove);
  }
  for (const auto &Name : Files)
    (void)sys::fs::remove(Name);
}

void sys::AddSignalHandler(SignalHandlerCallback Handler, void *Cookie, bool) {
  insertSignalHandler(Handler, Cookie);
}

void sys::CleanupOnSignal(uintptr_t) {
  RunInterruptHandlers();
  RunSignalHandlers();
}

// Win95 has no required DbgHelp dependency. Report the limitation when asked
// for a stack trace rather than trying to load an incompatible system DLL.
void sys::PrintStackTrace(raw_ostream &OS, int) {
  OS << "Stack tracing is unavailable on the legacy Windows host.\n";
}
void sys::PrintStackTraceOnErrorSignal(StringRef, bool) { registerHandler(); }
void sys::DisableSystemDialogsOnCrash() { ::SetErrorMode(SEM_NOGPFAULTERRORBOX); }
void sys::SetInterruptFunction(void (*Handler)()) {
  registerHandler();
  InterruptFunction.store(Handler);
}
void sys::SetInfoSignalFunction(void (*)()) {}
void sys::SetOneShotPipeSignalFunction(void (*Handler)()) {
  PipeFunction.store(Handler);
}
void sys::DefaultOneShotPipeSignalHandler() {
  Process::Exit(EX_IOERR, /*NoCleanup=*/true);
}
void sys::CallOneShotPipeSignalHandler() {
  if (auto Handler = PipeFunction.exchange(nullptr))
    Handler();
}
void sys::unregisterHandlers() {}

static bool findModulesAndOffsets(void **, int, const char **, intptr_t *,
                                  const char *, StringSaver &) {
  return false;
}
static bool printMarkupContext(raw_ostream &, const char *) { return false; }
