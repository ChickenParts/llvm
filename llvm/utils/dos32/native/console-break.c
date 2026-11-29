// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

extern int __llvm_libc_dos_exec_wait(const char *, const char *);

static volatile sig_atomic_t SignalCount;
static volatile sig_atomic_t LastSignal;
static volatile sig_atomic_t ReplacementCount;
static volatile sig_atomic_t MaskedSignalCount;
static volatile sig_atomic_t MaskedSignalMaskOK;
static volatile sig_atomic_t MaskedSignalInfoOK;

static void on_signal(int Signum) {
  ++SignalCount;
  LastSignal = Signum;
}

static void on_replacement(int Signum) {
  if (Signum == SIGINT)
    ++ReplacementCount;
}

static void on_abort(int Signum) {
  const char Marker = Signum == SIGABRT ? 'A' : '?';
  (void)write(STDOUT_FILENO, &Marker, 1);
}

static void on_masked_term(int Signum, siginfo_t *Info, void *Context) {
  sigset_t CurrentMask;
  ++MaskedSignalCount;
  MaskedSignalInfoOK = Signum == SIGTERM && Info && Info->si_signo == SIGTERM &&
                       Info->si_code == SI_TKILL && Context == NULL;
  MaskedSignalMaskOK = sigprocmask(SIG_BLOCK, NULL, &CurrentMask) == 0 &&
                       sigismember(&CurrentMask, SIGTERM) == 1 &&
                       sigismember(&CurrentMask, SIGINT) == 1;
}

static int read_console(int Argc, char **Argv) {
  if (!isatty(STDIN_FILENO))
    return 68;

  const char *Disposition = Argc > 2 ? Argv[2] : "catch";
  if (strcmp(Disposition, "catch") == 0) {
    if (signal(SIGINT, on_signal) != SIG_DFL)
      return 74;
  } else if (strcmp(Disposition, "ignore") == 0) {
    if (signal(SIGINT, SIG_IGN) != SIG_DFL)
      return 75;
  } else if (strcmp(Disposition, "default") != 0) {
    return 76;
  }

  static const char Ready[] = "DOS32BREAK_READY\r\n";
  int Serial = open("AUX", O_WRONLY);
  if (Serial < 0)
    return 69;
  ssize_t Written = write(Serial, Ready, sizeof(Ready) - 1);
  if (close(Serial) != 0 || Written != sizeof(Ready) - 1)
    return 69;

  char Input[16];
  ssize_t Count = read(STDIN_FILENO, Input, sizeof(Input));
  if (Count != 3 || Input[0] != 'n' || Input[1] != '\r' || Input[2] != '\n')
    return 72;

  const int ExpectedSignal = strcmp(Disposition, "catch") == 0 && Argc > 3 &&
                             strcmp(Argv[3], "event") == 0;
  if (ExpectedSignal) {
    if (SignalCount != 1 || LastSignal != SIGINT)
      return 77;
  } else if (SignalCount != 0) {
    return 78;
  }

  return write(STDOUT_FILENO, Input, Count) == Count ? 71 : 73;
}

static int software_signal_child(void) {
  errno = 0;
  if (signal(0, SIG_IGN) != SIG_ERR || errno != EINVAL)
    return 79;
  errno = 0;
  if (raise(0) != -1 || errno != EINVAL)
    return 79;

  if (signal(SIGINT, on_signal) != SIG_DFL)
    return 80;
  if (signal(SIGINT, on_replacement) != on_signal)
    return 81;
  if (raise(SIGINT) != 0 || SignalCount != 0 || ReplacementCount != 1)
    return 82;
  if (signal(SIGINT, on_signal) != on_replacement)
    return 83;
  if (raise(SIGINT) != 0 || SignalCount != 1 || LastSignal != SIGINT ||
      ReplacementCount != 1)
    return 84;
  if (signal(SIGINT, SIG_IGN) != on_signal)
    return 85;
  if (raise(SIGINT) != 0 || SignalCount != 1)
    return 86;
  if (signal(SIGINT, SIG_DFL) != SIG_IGN)
    return 87;

  // SIGTERM's default action is a normal DOS exit with status 128 + SIGTERM.
  if (raise(SIGTERM) == 0)
    return 88;
  return 89;
}

static int signal_mask_child(void) {
  struct sigaction Action;
  struct sigaction OldAction;
  struct sigaction ObservedAction;
  sigset_t ActionMask;
  sigset_t BlockSet;
  sigset_t OldMask;
  sigset_t CurrentMask;

  if (sigemptyset(&ActionMask) != 0 || sigaddset(&ActionMask, SIGINT) != 0)
    return 90;
  Action.sa_sigaction = on_masked_term;
  Action.sa_mask = ActionMask;
  Action.sa_flags = SA_SIGINFO;
  if (sigaction(SIGTERM, &Action, &OldAction) != 0)
    return 91;
  if (sigaction(SIGTERM, NULL, &ObservedAction) != 0 ||
      !(ObservedAction.sa_flags & SA_SIGINFO) ||
      sigismember(&ObservedAction.sa_mask, SIGINT) != 1)
    return 92;

  if (sigemptyset(&BlockSet) != 0 || sigaddset(&BlockSet, SIGTERM) != 0 ||
      sigprocmask(SIG_BLOCK, &BlockSet, &OldMask) != 0 ||
      sigismember(&OldMask, SIGTERM) != 0)
    return 93;
  if (raise(SIGTERM) != 0 || raise(SIGTERM) != 0 || MaskedSignalCount != 0)
    return 94;
  if (sigprocmask(SIG_UNBLOCK, &BlockSet, NULL) != 0 ||
      MaskedSignalCount != 1 || !MaskedSignalMaskOK || !MaskedSignalInfoOK)
    return 95;
  if (sigprocmask(SIG_BLOCK, NULL, &CurrentMask) != 0 ||
      sigismember(&CurrentMask, SIGTERM) != 0 ||
      sigismember(&CurrentMask, SIGINT) != 0)
    return 96;

  errno = 0;
  if (sigprocmask(42, &BlockSet, NULL) != -1 || errno != EINVAL)
    return 97;
  errno = 0;
  if (sigaddset(&BlockSet, 0) != -1 || errno != EINVAL)
    return 98;
  return 37;
}

static int run_pair(const char *Command, int ExpectedStatus) {
  const int Status = __llvm_libc_dos_exec_wait("CTLPROBE.EXE", Command);
  const int Next = __llvm_libc_dos_exec_wait("CTLPROBE.EXE", " test");
  const uint16_t Results[] = {(uint16_t)Status, (uint16_t)Next};
  if (Status < 0 || Status != ExpectedStatus || Next != 37 ||
      write(STDOUT_FILENO, Results, sizeof(Results)) != sizeof(Results))
    return 65;
  return 37;
}

int main(int Argc, char **Argv) {
  if (Argc > 1 && strcmp(Argv[1], "child") == 0)
    return read_console(Argc, Argv);
  if (Argc > 1 && strcmp(Argv[1], "software-child") == 0)
    return software_signal_child();
  if (Argc > 1 && strcmp(Argv[1], "signal-mask-child") == 0)
    return signal_mask_child();
  if (Argc > 1 && strcmp(Argv[1], "abort-caught-child") == 0) {
    (void)signal(SIGABRT, on_abort);
    abort();
  }
  if (Argc > 1 && strcmp(Argv[1], "abort-ignored-child") == 0) {
    (void)signal(SIGABRT, SIG_IGN);
    abort();
  }
  if (Argc > 1 && strcmp(Argv[1], "test") == 0)
    return 37;

  const char *Mode = Argc > 1 ? Argv[1] : "catch-control";
  if (strcmp(Mode, "catch-control") == 0)
    return run_pair(" child catch control", 71);
  if (strcmp(Mode, "catch-event") == 0)
    return run_pair(" child catch event", 71);
  if (strcmp(Mode, "ignore-event") == 0)
    return run_pair(" child ignore event", 71);
  if (strcmp(Mode, "default-event") == 0)
    return run_pair(" child default event", 130);
  if (strcmp(Mode, "software") == 0)
    return run_pair(" software-child", 143);
  if (strcmp(Mode, "signal-mask") == 0)
    return run_pair(" signal-mask-child", 37);
  if (strcmp(Mode, "abort-caught") == 0)
    return run_pair(" abort-caught-child", 134);
  if (strcmp(Mode, "abort-ignored") == 0)
    return run_pair(" abort-ignored-child", 134);
  return 64;
}
