//===- DOS/Signals.inc - DOS32 diagnostic support ---------------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "llvm/ADT/STLExtras.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/Support/Errno.h"
#include "llvm/Support/ExitCodes.h"
#include <cstdlib>
#include <unwind.h>

extern "C" int __llvm_libc_dos_true_name(const char *Path, char *Result,
                                         size_t ResultSize);

namespace {

SmallVector<std::string, 4> &filesToRemove() {
  static SmallVector<std::string, 4> Files;
  return Files;
}

std::error_code cleanupPath(StringRef Filename, SmallVectorImpl<char> &Path) {
  auto BypassSandbox = sys::sandbox::scopedDisable();
  SmallString<128> Input(Filename);
  char Canonical[260];
  // TrueName resolves drive-relative paths even before the output exists.
  if (__llvm_libc_dos_true_name(Input.c_str(), Canonical, sizeof(Canonical)) <
      0)
    return errnoAsErrorCode();
  StringRef Resolved(Canonical);
  Path.assign(Resolved.begin(), Resolved.end());
  return {};
}

struct Backtrace {
  std::array<uintptr_t, 64> Addresses;
  unsigned Count = 0;
  unsigned Limit;
};

_Unwind_Reason_Code collectFrame(_Unwind_Context *Context, void *Arg) {
  auto &Trace = *static_cast<Backtrace *>(Arg);
  uintptr_t IP = _Unwind_GetIP(Context);
  if (!IP)
    return _URC_END_OF_STACK;
  Trace.Addresses[Trace.Count++] = IP;
  return Trace.Count < Trace.Limit ? _URC_NO_REASON : _URC_END_OF_STACK;
}

} // namespace

bool sys::RemoveFileOnSignal(StringRef Filename, std::string *ErrMsg) {
  SmallString<128> Path;
  if (std::error_code EC = cleanupPath(Filename, Path)) {
    if (ErrMsg)
      *ErrMsg = EC.message();
    return true;
  }
  auto &Files = filesToRemove();
  if (!llvm::is_contained(Files, Path.str()))
    Files.push_back(Path.str().str());
  return false;
}

void sys::DontRemoveFileOnSignal(StringRef Filename) {
  SmallString<128> Path;
  if (cleanupPath(Filename, Path))
    return;
  auto &Files = filesToRemove();
  auto It = llvm::find(Files, Path.str());
  if (It != Files.end())
    Files.erase(It);
}

void sys::RunInterruptHandlers() {
  auto BypassSandbox = sandbox::scopedDisable();
  SmallVector<std::string, 4> Files;
  Files.swap(filesToRemove());
  for (const auto &File : Files)
    (void)fs::remove(File);
}

void sys::AddSignalHandler(SignalHandlerCallback Handler, void *Cookie, bool) {
  insertSignalHandler(Handler, Cookie);
}

void sys::CleanupOnSignal(uintptr_t) {
  RunInterruptHandlers();
  RunSignalHandlers();
}

void sys::PrintStackTrace(raw_ostream &OS, int Depth) {
  Backtrace Trace;
  // Skip the PrintStackTrace frame itself. Depth <= 0 requests the full trace.
  Trace.Limit =
      Depth > 0 && static_cast<unsigned>(Depth) < Trace.Addresses.size()
          ? static_cast<unsigned>(Depth) + 1
          : Trace.Addresses.size();
  _Unwind_Backtrace(collectFrame, &Trace);
  for (unsigned I = 1; I < Trace.Count; ++I)
    OS << '#' << I - 1 << ' '
       << format_ptr(reinterpret_cast<void *>(Trace.Addresses[I])) << '\n';
}

// DOS32 currently provides synchronous cleanup and explicit backtraces.
// The DOS/DPMI host retains ownership of Ctrl-Break and processor faults.
void sys::PrintStackTraceOnErrorSignal(StringRef, bool) {}
void sys::DisableSystemDialogsOnCrash() {}
void sys::SetInterruptFunction(void (*)()) {}
void sys::SetInfoSignalFunction(void (*)()) {}
void sys::SetOneShotPipeSignalFunction(void (*)()) {}
void sys::DefaultOneShotPipeSignalHandler() { std::exit(EX_IOERR); }
void sys::unregisterHandlers() {}

// The raw PCs are available through PrintStackTrace. Symbolizer markup and
// module offsets are unavailable for the flat MZ payload.
static bool findModulesAndOffsets(void **, int, const char **, intptr_t *,
                                  const char *, StringSaver &) {
  return false;
}

static bool printMarkupContext(raw_ostream &, const char *) { return false; }
