//===-- DOS implementation of signal and raise ---------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/signal/signal.h"
#include "src/signal/raise.h"

#include "hdr/errno_macros.h"
#include "hdr/signal_macros.h"
#include "src/__support/common.h"
#include "src/__support/libc_errno.h"
#include "src/stdlib/_Exit.h"

#include <stdint.h>

extern "C" {
int __llvm_libc_dos_dpmi_get_protected_vector(uint32_t, uint16_t *, uint32_t *);
int __llvm_libc_dos_dpmi_set_protected_vector(uint32_t, uint32_t, uint32_t);
int __llvm_libc_dos_dpmi_get_segment_base(uint32_t, uint32_t *);
int __llvm_libc_dos_dpmi_lock_linear_region(uint32_t, uint32_t);
int __llvm_libc_dos_dpmi_unlock_linear_region(uint32_t, uint32_t);
uint32_t __llvm_libc_dos_get_cs(void);
uint32_t __llvm_libc_dos_get_ds(void);
void __llvm_libc_dos_int23_handler(void);
extern char __llvm_libc_dos_int23_handler_end[];
volatile int __llvm_libc_dos_pending_signal = 0;
volatile uint16_t __llvm_libc_dos_signal_data_selector = 0;
}

namespace LIBC_NAMESPACE_DECL {
namespace {

using SignalHandler = void (*)(int);

constexpr uint32_t DOS_INT23 = 0x23;

#ifdef LIBC_TARGET_DOS32_COOPERATIVE_THREADS
SignalHandler SignalHandlers[32] = {};
#else
SignalHandler SignalHandlers[16] = {};
#endif

uint16_t PreviousInt23Selector = 0;
uint32_t PreviousInt23Offset = 0;
uint32_t CodeLockAddress = 0;
uint32_t CodeLockSize = 0;
uint32_t DataLockAddress = 0;
uint32_t DataLockSize = 0;
bool CodeLocked = false;
bool DataLocked = false;
bool InitializationAttempted = false;
bool Int23Installed = false;

bool isSupportedSignal(int Signum) {
  switch (Signum) {
  case SIGABRT:
  case SIGFPE:
  case SIGILL:
  case SIGINT:
  case SIGSEGV:
  case SIGTERM:
    return true;
#ifdef LIBC_TARGET_DOS32_COOPERATIVE_THREADS
  case 26: // SIGVTALRM is dispatched at cooperative runtime poll points.
    return true;
#endif

  default:
    return false;
  }
}

bool addLinearBase(uint32_t Base, uint32_t Offset, uint32_t &Address) {
  if (Offset > UINT32_MAX - Base)
    return false;
  Address = Base + Offset;
  return true;
}

uint32_t functionOffset(void (*Function)(void)) {
  return static_cast<uint32_t>(reinterpret_cast<uintptr_t>(Function));
}

uint32_t objectOffset(const volatile void *Object) {
  return static_cast<uint32_t>(reinterpret_cast<uintptr_t>(Object));
}

void releaseLocks() {
  if (DataLocked && __llvm_libc_dos_dpmi_unlock_linear_region(
                        DataLockAddress, DataLockSize) == 0)
    DataLocked = false;
  if (CodeLocked && __llvm_libc_dos_dpmi_unlock_linear_region(
                        CodeLockAddress, CodeLockSize) == 0)
    CodeLocked = false;
}

bool lockSignalCodeAndData() {
  const auto CodeSelector = static_cast<uint16_t>(__llvm_libc_dos_get_cs());
  const auto DataSelector = static_cast<uint16_t>(__llvm_libc_dos_get_ds());
  uint32_t CodeBase = 0;
  uint32_t DataBase = 0;
  if (!CodeSelector || !DataSelector ||
      __llvm_libc_dos_dpmi_get_segment_base(CodeSelector, &CodeBase) != 0 ||
      __llvm_libc_dos_dpmi_get_segment_base(DataSelector, &DataBase) != 0 ||
      CodeBase != DataBase)
    return false;

  uint32_t CodeStart = 0;
  uint32_t CodeEnd = 0;
  if (!addLinearBase(CodeBase, functionOffset(__llvm_libc_dos_int23_handler),
                     CodeStart) ||
      !addLinearBase(CodeBase, objectOffset(__llvm_libc_dos_int23_handler_end),
                     CodeEnd) ||
      CodeEnd <= CodeStart)
    return false;

  CodeLockAddress = CodeStart;
  CodeLockSize = CodeEnd - CodeStart;
  if (__llvm_libc_dos_dpmi_lock_linear_region(CodeLockAddress, CodeLockSize) !=
      0)
    return false;
  CodeLocked = true;

  // The interrupt stub reads this word through readable CS, switches to DS,
  // and then writes the pending flag. The loader gives CS and DS the same base.
  __llvm_libc_dos_signal_data_selector = DataSelector;

  uint32_t PendingAddress = 0;
  uint32_t SelectorAddress = 0;
  if (!addLinearBase(DataBase, objectOffset(&__llvm_libc_dos_pending_signal),
                     PendingAddress) ||
      !addLinearBase(DataBase,
                     objectOffset(&__llvm_libc_dos_signal_data_selector),
                     SelectorAddress) ||
      PendingAddress > UINT32_MAX - sizeof(__llvm_libc_dos_pending_signal) ||
      SelectorAddress >
          UINT32_MAX - sizeof(__llvm_libc_dos_signal_data_selector)) {
    releaseLocks();
    return false;
  }
  const uint32_t DataStart =
      PendingAddress < SelectorAddress ? PendingAddress : SelectorAddress;
  const uint32_t PendingEnd =
      PendingAddress + sizeof(__llvm_libc_dos_pending_signal);
  const uint32_t SelectorEnd =
      SelectorAddress + sizeof(__llvm_libc_dos_signal_data_selector);
  const uint32_t DataEnd = PendingEnd > SelectorEnd ? PendingEnd : SelectorEnd;
  DataLockAddress = DataStart;
  DataLockSize = DataEnd - DataStart;

  if (__llvm_libc_dos_dpmi_lock_linear_region(DataLockAddress, DataLockSize) !=
      0) {
    releaseLocks();
    return false;
  }
  DataLocked = true;
  return true;
}

bool installInt23Handler() {
  if (!lockSignalCodeAndData())
    return false;

  if (__llvm_libc_dos_dpmi_get_protected_vector(
          DOS_INT23, &PreviousInt23Selector, &PreviousInt23Offset) != 0) {
    releaseLocks();
    return false;
  }

  const auto CodeSelector = __llvm_libc_dos_get_cs();
  const auto HandlerOffset = functionOffset(__llvm_libc_dos_int23_handler);
  if (__llvm_libc_dos_dpmi_set_protected_vector(DOS_INT23, CodeSelector,
                                                HandlerOffset) != 0) {
    releaseLocks();
    return false;
  }
  Int23Installed = true;
  return true;
}

void initializeSignalSupport() {
  if (InitializationAttempted)
    return;
  InitializationAttempted = true;
  (void)installInt23Handler();
}

void dispatchSignal(int Signum) {
  const auto Handler = SignalHandlers[Signum];
  if (Handler == SIG_IGN)
    return;
  if (Handler == SIG_DFL) {
    // Native DOS applications use a normal DOS termination with the portable
    // 128 + signal-number status for default C signal actions.
    LIBC_NAMESPACE::_Exit(128 + Signum);
  }
  Handler(Signum);
}

} // namespace

using signal_handler = SignalHandler;

LLVM_LIBC_FUNCTION(signal_handler, signal,
                   (int Signum, signal_handler Handler)) {
  if (!isSupportedSignal(Signum) || Handler == SIG_ERR) {
    libc_errno = EINVAL;
    return SIG_ERR;
  }

  initializeSignalSupport();
  const auto Previous = SignalHandlers[Signum];
  SignalHandlers[Signum] = Handler;
  return Previous;
}

LLVM_LIBC_FUNCTION(int, raise, (int Signum)) {
  if (!isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }

  initializeSignalSupport();
  dispatchSignal(Signum);
  return 0;
}

extern "C" void __dos32_libc_dispatch_thread_signal(int Signum) {
#ifdef LIBC_TARGET_DOS32_COOPERATIVE_THREADS
  if (isSupportedSignal(Signum)) {
    initializeSignalSupport();
    dispatchSignal(Signum);
  }
#else
  (void)Signum;
#endif
}

extern "C" void __llvm_libc_dos_signal_initialize(void) {
  initializeSignalSupport();
}

extern "C" void __llvm_libc_dos_dispatch_pending_signal(void) {
  if (!__llvm_libc_dos_pending_signal)
    return;

  __llvm_libc_dos_pending_signal = 0;
  dispatchSignal(SIGINT);
}

extern "C" void __llvm_libc_dos_signal_shutdown(void) {
  if (Int23Installed) {
    if (__llvm_libc_dos_dpmi_set_protected_vector(
            DOS_INT23, PreviousInt23Selector, PreviousInt23Offset) != 0)
      return;
    Int23Installed = false;
  }
  releaseLocks();
}

} // namespace LIBC_NAMESPACE_DECL
