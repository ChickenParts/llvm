// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <unistd.h>
extern char **environ;
extern int __llvm_libc_dos_exec_wait(const char *, const char *);
int main(void) {
  char args[80];
  if (getpid() <= 0 || getppid() <= 0)
    return printf("FAIL 1 errno=%d\n", errno), 1;
  snprintf(args, sizeof(args), " %ld \"one two\" \"\"", (long)getpid());
  int direct = __llvm_libc_dos_exec_wait("CHILD.EXE", args);
  if (direct != 23)
    return printf("FAIL 2 errno=%d status=%d\n", errno, direct), 2;
  if (!system(NULL))
    return printf("FAIL 3 errno=%d\n", errno), 3;
  int status = system("CHILD.EXE SHELL \"one two\" \"\"");
  if (status == -1 || !WIFEXITED(status) || WEXITSTATUS(status) != 0)
    return printf("FAIL 4 errno=%d status=%d\n", errno, status), 4;
  FILE *marker = fopen("SHELL.OK", "r");
  if (!marker || fgetc(marker) != 'o' || fgetc(marker) != 'k' ||
      fclose(marker) || unlink("SHELL.OK"))
    return 11;
  char *const argv[] = {"CHILD.EXE", "SHELL", "one two", "", NULL};
  errno = 0;
  if (execv("CHILD.EXE", argv) != -1 || errno != ENOTSUP)
    return printf("FAIL 5 errno=%d\n", errno), 5;
  errno = 0;
  if (execve("CHILD.EXE", argv, environ) != -1 || errno != ENOTSUP)
    return printf("FAIL 6 errno=%d\n", errno), 6;
  errno = 0;
  if (execl("CHILD.EXE", "CHILD.EXE", "SHELL", "one two", "", NULL) != -1 ||
      errno != ENOTSUP)
    return printf("FAIL 7 errno=%d\n", errno), 7;
  errno = 0;
  if (execle("CHILD.EXE", "CHILD.EXE", "SHELL", "one two", "", NULL, environ) !=
          -1 ||
      errno != ENOTSUP)
    return printf("FAIL 8 errno=%d\n", errno), 8;
  int untouched = 123;
  errno = 0;
  if (waitpid(-1, &untouched, WNOHANG) != -1 || errno != ECHILD ||
      untouched != 123)
    return printf("FAIL 9 errno=%d\n", errno), 9;
  errno = 0;
  if (waitpid(-1, &untouched, 0x1000) != -1 || errno != EINVAL ||
      untouched != 123)
    return 13;
  errno = 0;
  if (wait(&untouched) != -1 || errno != ECHILD || untouched != 123)
    return 16;
  char **saved = environ;
  char *altered[] = {"COMSPEC=A:\\COMMAND.COM", "PROC_TEST=changed", NULL};
  environ = altered;
  errno = 0;
  if (system("CHILD.EXE SHELL \"one two\" \"\"") != -1 || errno != ENOTSUP)
    return printf("FAIL 10 errno=%d\n", errno), 10;
  environ = saved;
  if (fopen("SHELL.OK", "r") != NULL)
    return 12;
  char long_command[140];
  for (unsigned i = 0; i < sizeof(long_command) - 1; ++i)
    long_command[i] = 'X';
  long_command[sizeof(long_command) - 1] = 0;
  errno = 0;
  if (system(long_command) != -1 || errno != E2BIG)
    return 14;
  char *missing[] = {"COMSPEC=A:\\MISSING.COM", NULL};
  environ = missing;
  errno = 0;
  if (system(NULL) != 0 || system("ECHO X") != -1 || errno != ENOENT)
    return 15;
  environ = saved;
  puts("DOS32 PROCESS PASS");
  return 37;
}
