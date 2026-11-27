// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <fcntl.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>

extern int __llvm_libc_dos_exec_wait(const char *, const char *);

static int read_console(void) {
  if (!isatty(STDIN_FILENO))
    return 68;
  static const char Ready[] = "DOS32BREAK_READY\r\n";
  int Serial = open("AUX", O_WRONLY);
  if (Serial < 0)
    return 69;
  ssize_t Written = write(Serial, Ready, sizeof(Ready) - 1);
  if (close(Serial) != 0 || Written != sizeof(Ready) - 1)
    return 69;

  char Input[16];
  ssize_t Count = read(STDIN_FILENO, Input, sizeof(Input));
  if (Count <= 0)
    return 72;
  return write(STDOUT_FILENO, Input, Count) == Count ? 71 : 73;
}

int main(int Argc, char **Argv) {
  if (Argc > 1 && strcmp(Argv[1], "child") == 0)
    return read_console();
  if (Argc > 1 && strcmp(Argv[1], "test") == 0)
    return 37;

  int Status = __llvm_libc_dos_exec_wait("CTLPROBE.EXE", " child");
  int Next = __llvm_libc_dos_exec_wait("CTLPROBE.EXE", " test");
  // Preserve both bytes of each DOS EXEC result, including its termination
  // type. A Ctrl-Break termination has type 1, while a normal exit has type 0.
  const uint16_t Results[] = {(uint16_t)Status, (uint16_t)Next};
  if (Status < 0 || Next != 37 ||
      write(STDOUT_FILENO, Results, sizeof(Results)) != sizeof(Results))
    return 65;
  return 37;
}
