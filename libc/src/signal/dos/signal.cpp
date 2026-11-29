//===-- DOS implementation of signal and raise ---------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include "src/signal/signal.h"
#include "src/signal/raise.h"
#include "src/signal/sigaction.h"
#include "src/signal/sigaddset.h"
#include "src/signal/sigdelset.h"
#include "src/signal/sigemptyset.h"
#include "src/signal/sigfillset.h"
#include "src/signal/sigismember.h"
#include "src/signal/sigprocmask.h"

#include "hdr/errno_macros.h"
#include "hdr/signal_macros.h"
#include "hdr/types/sigset_t.h"
#include "hdr/types/struct_sigaction.h"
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

// The optional pthread archive provides this hook. A normal DOS32 executable
// remains able to link the libc signal entrypoints without that archive.
int __dos32_pthread_current_signal_slot(void) __attribute__((weak));
}

namespace LIBC_NAMESPACE_DECL {
namespace {

using SignalHandler = void (*)(int);

constexpr uint32_t DOS_INT23 = 0x23;
constexpr uint32_t MAX_SIGNAL_NUMBER = 32;
constexpr uint32_t MAX_SIGNAL_SLOTS = 32;

struct sigaction SignalActions[MAX_SIGNAL_NUMBER] = {};
uint32_t SignalMasks[MAX_SIGNAL_SLOTS] = {};
uint32_t PendingSignals[MAX_SIGNAL_SLOTS] = {};
int PendingSignalCodes[MAX_SIGNAL_SLOTS][MAX_SIGNAL_NUMBER] = {};
bool DispatchingSignals[MAX_SIGNAL_SLOTS] = {};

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

uint32_t signalBit(int Signum) { return uint32_t(1) << (Signum - 1); }

uint32_t supportedSignalMask() {
  uint32_t Mask = 0;
  for (int Signum = 1; Signum <= int(MAX_SIGNAL_NUMBER); ++Signum) {
    if (isSupportedSignal(Signum))
      Mask |= signalBit(Signum);
  }
  return Mask;
}

uint32_t signalSetBits(const sigset_t &Set) {
  return static_cast<uint32_t>(Set.__signals[0]);
}

void setSignalSetBits(sigset_t &Set, uint32_t Bits) {
  Set.__signals[0] = static_cast<unsigned long>(Bits);
}

uint32_t signalSlot() {
  if (__dos32_pthread_current_signal_slot) {
    const int Slot = __dos32_pthread_current_signal_slot();
    if (Slot >= 0 && static_cast<uint32_t>(Slot) < MAX_SIGNAL_SLOTS)
      return static_cast<uint32_t>(Slot);
  }
  return 0;
}

uint32_t currentSignalMask() { return SignalMasks[signalSlot()]; }

void storeCurrentSignalMask(uint32_t Mask) {
  SignalMasks[signalSlot()] = Mask & supportedSignalMask();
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

void drainPendingSignals();

void queueSignal(int Signum, int SignalCode) {
  const uint32_t Slot = signalSlot();
  const uint32_t Bit = signalBit(Signum);
  if (!(PendingSignals[Slot] & Bit))
    PendingSignalCodes[Slot][Signum] = SignalCode;
  PendingSignals[Slot] |= Bit;
}

void dispatchSignal(int Signum, int SignalCode) {
  const uint32_t Slot = signalSlot();
  const uint32_t Bit = signalBit(Signum);
  const auto Action = SignalActions[Signum];
  const auto Handler = Action.sa_handler;

  if (Handler == SIG_IGN)
    return;
  if (currentSignalMask() & Bit) {
    queueSignal(Signum, SignalCode);
    return;
  }
  if (Handler == SIG_DFL) {
    // Native DOS applications use normal DOS termination with the portable
    // 128 + signal-number status for default C signal actions.
    LIBC_NAMESPACE::_Exit(128 + Signum);
  }

  const bool WasDispatching = DispatchingSignals[Slot];
  DispatchingSignals[Slot] = true;
  const uint32_t PreviousMask = currentSignalMask();
  const uint32_t HandlerMask =
      PreviousMask | signalSetBits(Action.sa_mask) | Bit;
  storeCurrentSignalMask(HandlerMask);
  if (Action.sa_flags & SA_SIGINFO) {
    siginfo_t Info = {};
    Info.si_signo = Signum;
    Info.si_errno = 0;
    Info.si_code = SignalCode;
    Action.sa_sigaction(Signum, &Info, nullptr);
  } else {
    Handler(Signum);
  }
  storeCurrentSignalMask(PreviousMask);
  DispatchingSignals[Slot] = WasDispatching;
  if (!WasDispatching)
    drainPendingSignals();
}

void drainPendingSignals() {
  const uint32_t Slot = signalSlot();
  if (DispatchingSignals[Slot])
    return;

  DispatchingSignals[Slot] = true;
  for (;;) {
    const uint32_t Ready =
        PendingSignals[Slot] & ~currentSignalMask() & supportedSignalMask();
    if (!Ready)
      break;
    int Signum = 1;
    while (!(Ready & signalBit(Signum)))
      ++Signum;
    PendingSignals[Slot] &= ~signalBit(Signum);
    const int SignalCode = PendingSignalCodes[Slot][Signum];
    PendingSignalCodes[Slot][Signum] = 0;
    dispatchSignal(Signum, SignalCode);
  }
  DispatchingSignals[Slot] = false;
}

void requestSignal(int Signum, int SignalCode) {
  if (SignalActions[Signum].sa_handler == SIG_IGN)
    return;
  if (currentSignalMask() & signalBit(Signum)) {
    queueSignal(Signum, SignalCode);
    return;
  }
  dispatchSignal(Signum, SignalCode);
}

} // namespace

using signal_handler = SignalHandler;

LLVM_LIBC_FUNCTION(signal_handler, signal,
                   (int Signum, signal_handler Handler)) {
  if (!isSupportedSignal(Signum) || Handler == SIG_ERR) {
    libc_errno = EINVAL;
    return SIG_ERR;
  }

  struct sigaction NewAction = {};
  struct sigaction OldAction = {};
  NewAction.sa_handler = Handler;
  setSignalSetBits(NewAction.sa_mask, 0);
  if (sigaction(Signum, &NewAction, &OldAction) != 0)
    return SIG_ERR;
  return OldAction.sa_handler;
}

LLVM_LIBC_FUNCTION(int, raise, (int Signum)) {
  if (!isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }

  initializeSignalSupport();
  requestSignal(Signum, SI_TKILL);
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigaction,
                   (int Signum, const struct sigaction *__restrict NewAction,
                    struct sigaction *__restrict OldAction)) {
  if (!isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }
  if (NewAction && ((NewAction->sa_flags & ~SA_SIGINFO) != 0 ||
                    NewAction->sa_handler == SIG_ERR)) {
    libc_errno = EINVAL;
    return -1;
  }

  if (OldAction)
    *OldAction = SignalActions[Signum];
  if (!NewAction)
    return 0;

  initializeSignalSupport();
  SignalActions[Signum] = *NewAction;
  if (NewAction->sa_handler == SIG_IGN) {
    const uint32_t Bit = signalBit(Signum);
    for (uint32_t Slot = 0; Slot < MAX_SIGNAL_SLOTS; ++Slot) {
      PendingSignals[Slot] &= ~Bit;
      PendingSignalCodes[Slot][Signum] = 0;
    }
  }
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigprocmask,
                   (int How, const sigset_t *__restrict Set,
                    sigset_t *__restrict OldSet)) {
  if (Set && How != SIG_BLOCK && How != SIG_UNBLOCK && How != SIG_SETMASK) {
    libc_errno = EINVAL;
    return -1;
  }

  const uint32_t OldMask = currentSignalMask();
  if (OldSet)
    setSignalSetBits(*OldSet, OldMask);
  if (!Set)
    return 0;

  const uint32_t Requested = signalSetBits(*Set) & supportedSignalMask();
  uint32_t NewMask = OldMask;
  switch (How) {
  case SIG_BLOCK:
    NewMask |= Requested;
    break;
  case SIG_UNBLOCK:
    NewMask &= ~Requested;
    break;
  case SIG_SETMASK:
    NewMask = Requested;
    break;
  }
  storeCurrentSignalMask(NewMask);
  drainPendingSignals();
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigemptyset, (sigset_t * Set)) {
  if (!Set) {
    libc_errno = EINVAL;
    return -1;
  }
  setSignalSetBits(*Set, 0);
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigfillset, (sigset_t * Set)) {
  if (!Set) {
    libc_errno = EINVAL;
    return -1;
  }
  setSignalSetBits(*Set, supportedSignalMask());
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigaddset, (sigset_t * Set, int Signum)) {
  if (!Set || !isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }
  setSignalSetBits(*Set, signalSetBits(*Set) | signalBit(Signum));
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigdelset, (sigset_t * Set, int Signum)) {
  if (!Set || !isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }
  setSignalSetBits(*Set, signalSetBits(*Set) & ~signalBit(Signum));
  return 0;
}

LLVM_LIBC_FUNCTION(int, sigismember, (const sigset_t *Set, int Signum)) {
  if (!Set || !isSupportedSignal(Signum)) {
    libc_errno = EINVAL;
    return -1;
  }
  return (signalSetBits(*Set) & signalBit(Signum)) ? 1 : 0;
}

extern "C" void __dos32_libc_dispatch_thread_signal(int Signum) {
#ifdef LIBC_TARGET_DOS32_COOPERATIVE_THREADS
  if (isSupportedSignal(Signum)) {
    initializeSignalSupport();
    requestSignal(Signum, SI_TKILL);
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
  requestSignal(SIGINT, SI_KERNEL);
}

// Dispatch the DOS Ctrl-C indication at a sleep interruption point. A masked
// or ignored signal does not interrupt the wait, though a masked signal is
// retained by requestSignal for later delivery.
extern "C" int __llvm_libc_dos_dispatch_sleep_signal(void) {
  if (!__llvm_libc_dos_pending_signal)
    return 0;
  const bool interrupted = SignalActions[SIGINT].sa_handler != SIG_IGN &&
                           !(currentSignalMask() & signalBit(SIGINT));
  __llvm_libc_dos_pending_signal = 0;
  requestSignal(SIGINT, SI_KERNEL);
  return interrupted;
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

extern "C" void __llvm_libc_dos_signal_clone_thread_state(int ParentSlot,
                                                          int ChildSlot) {
  if (ParentSlot < 0 || ChildSlot < 0 ||
      static_cast<uint32_t>(ParentSlot) >= MAX_SIGNAL_SLOTS ||
      static_cast<uint32_t>(ChildSlot) >= MAX_SIGNAL_SLOTS)
    return;
  SignalMasks[ChildSlot] = SignalMasks[ParentSlot];
  PendingSignals[ChildSlot] = 0;
  for (uint32_t Signum = 0; Signum < MAX_SIGNAL_NUMBER; ++Signum)
    PendingSignalCodes[ChildSlot][Signum] = 0;
  DispatchingSignals[ChildSlot] = false;
}

} // namespace LIBC_NAMESPACE_DECL
