// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <dos32/process.h>

#ifndef O_CLOEXEC
#define O_CLOEXEC 0x10000
#define TEST_HAS_O_CLOEXEC 0
#else
#define TEST_HAS_O_CLOEXEC 1
#endif

_Static_assert(sizeof(dos32_process_status) == 2,
               "DOS process status must expose the raw AH/AL pair");

extern char **environ;
extern int __llvm_libc_dos_exec_wait(const char *, const char *);

static int fail(int code, const char *where) {
  printf("FAIL %s errno=%d\n", where, errno);
  return code;
}

static int check_redirected_spawn(void) {
  static const char Expected[] = "CHILD-REDIRECT-OK";
  const int output = open("REDIRECT.OUT",
                          O_WRONLY | O_CREAT | O_TRUNC | O_BINARY, 0600);
  const int saved_stdout = dup(STDOUT_FILENO);
  if (output < 0 || saved_stdout < 0 || fflush(stdout) != 0 ||
      dup2(output, STDOUT_FILENO) != STDOUT_FILENO) {
    if (output >= 0)
      close(output);
    if (saved_stdout >= 0)
      close(saved_stdout);
    return fail(41, "prepare redirected spawn");
  }
  if (close(output) != 0) {
    (void)dup2(saved_stdout, STDOUT_FILENO);
    (void)close(saved_stdout);
    return fail(42, "close redirected source");
  }

  dos32_process_status status = {0xff, 0xa5};
  errno = EDOM;
  const int spawn_result = dos32_spawn_wait("CHILD.EXE", " REDIRECT", &status);
  const int spawn_errno = errno;
  const int restore_result = dup2(saved_stdout, STDOUT_FILENO);
  const int close_result = close(saved_stdout);
  if (spawn_result != 0 ||
      status.termination_type != DOS32_PROCESS_TERMINATION_NORMAL ||
      status.exit_code != 29 || spawn_errno != EDOM ||
      restore_result != STDOUT_FILENO || close_result != 0) {
    printf("FAIL redirect result=%d type=%u code=%u spawn_errno=%d "
           "restore=%d close=%d errno=%d\n",
           spawn_result, status.termination_type, status.exit_code, spawn_errno,
           restore_result, close_result, errno);
    return 43;
  }

  const int input = open("REDIRECT.OUT", O_RDONLY | O_BINARY);
  char actual[sizeof(Expected)];
  const ssize_t count = input < 0 ? -1 : read(input, actual, sizeof(actual));
  const int input_close = input < 0 ? 0 : close(input);
  if (count != (ssize_t)(sizeof(Expected) - 1) ||
      memcmp(actual, Expected, sizeof(Expected) - 1) != 0 || input_close != 0 ||
      unlink("REDIRECT.OUT") != 0)
    return fail(44, "redirected child output");
  return 0;
}

int main(void) {
  char args[80];
  if (getpid() <= 0 || getppid() <= 0)
    return printf("FAIL 1 errno=%d\n", errno), 1;
  snprintf(args, sizeof(args), " %ld \"one two\" \"\"", (long)getpid());
  dos32_process_status spawned = {0xff, 0xa5};
  errno = EDOM;
  if (dos32_spawn_wait("CHILD.EXE", args, &spawned) != 0 ||
      spawned.termination_type != DOS32_PROCESS_TERMINATION_NORMAL ||
      spawned.exit_code != 23 || errno != EDOM)
    return printf("FAIL public spawn errno=%d type=%u code=%u\n", errno,
                  spawned.termination_type, spawned.exit_code), 40;
  int direct = __llvm_libc_dos_exec_wait("CHILD.EXE", args);
  if (direct != 23)
    return printf("FAIL 2 errno=%d status=%d\n", errno, direct), 2;

  int mutable_fd = open("MUTABLE.TMP", O_RDWR | O_CREAT | O_TRUNC | O_BINARY,
                        0600);
  if (mutable_fd < 0 || fcntl(mutable_fd, F_GETFD) != 0)
    return fail(17, "F_GETFD initial");
  errno = 0;
  if (fcntl(mutable_fd, F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(mutable_fd, F_GETFD) != FD_CLOEXEC)
    return fail(18, "F_SETFD set");
  if (fcntl(mutable_fd, F_SETFD, 0) != 0 ||
      fcntl(mutable_fd, F_GETFD) != 0)
    return fail(19, "F_SETFD clear");
  errno = 0;
  if (fcntl(mutable_fd, F_SETFD, FD_CLOEXEC | 2) != -1 || errno != EINVAL)
    return fail(20, "F_SETFD invalid bits");
  if (!TEST_HAS_O_CLOEXEC)
    return fail(22, "missing O_CLOEXEC macro");
  int close_on_exec_fd = open("MUTABLE.TMP", O_RDONLY | O_BINARY |
                                                       O_NONBLOCK | O_CLOEXEC);
  int inherited_fd = open("INHERIT.TMP", O_RDWR | O_CREAT | O_TRUNC | O_BINARY,
                          0600);
  if (close_on_exec_fd < 0 || inherited_fd < 0 ||
      fcntl(close_on_exec_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(inherited_fd, F_GETFD) != 0)
    return fail(23, "open O_CLOEXEC");
  if (fcntl(mutable_fd, F_SETFD, FD_CLOEXEC) != 0 ||
      fcntl(mutable_fd, F_GETFD) != FD_CLOEXEC)
    return fail(39, "F_SETFD before EXEC");
  int close_status = fcntl(close_on_exec_fd, F_GETFL);
  if ((close_status & (O_ACCMODE | O_NONBLOCK)) !=
      (O_RDONLY | O_NONBLOCK))
    return fail(32, "open O_NONBLOCK status");
  if (fcntl(close_on_exec_fd, F_SETFL, close_status & ~O_NONBLOCK) != 0 ||
      (fcntl(close_on_exec_fd, F_GETFL) & O_NONBLOCK) ||
      fcntl(close_on_exec_fd, F_SETFL, close_status) != 0 ||
      !(fcntl(close_on_exec_fd, F_GETFL) & O_NONBLOCK))
    return fail(33, "F_SETFL regular O_NONBLOCK");

  int duplicated_fd = dup(close_on_exec_fd);
  int dup2_target = open("DUP2.TMP", O_RDWR | O_CREAT | O_TRUNC | O_BINARY |
                                            O_CLOEXEC,
                         0600);
  if (duplicated_fd < 0 || dup2_target < 0 ||
      fcntl(duplicated_fd, F_GETFD) != 0 ||
      !(fcntl(duplicated_fd, F_GETFL) & O_NONBLOCK) ||
      dup2(close_on_exec_fd, dup2_target) != dup2_target ||
      fcntl(dup2_target, F_GETFD) != 0 ||
      !(fcntl(dup2_target, F_GETFL) & O_NONBLOCK))
    return fail(24, "dup close-on-exec clearing");

  snprintf(args, sizeof(args), " CLOEXEC %d %d %d %d %d", close_on_exec_fd,
           mutable_fd, inherited_fd, duplicated_fd, dup2_target);
  errno = EDOM;
  if (dos32_spawn_wait("CHILD.EXE", args, &spawned) != 0 ||
      spawned.termination_type != DOS32_PROCESS_TERMINATION_NORMAL ||
      spawned.exit_code != 23 || errno != EDOM)
    return printf("FAIL 25 errno=%d type=%u code=%u\n", errno,
                  spawned.termination_type, spawned.exit_code), 25;
  if (fcntl(close_on_exec_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(mutable_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(inherited_fd, F_GETFD) != 0 || fcntl(duplicated_fd, F_GETFD) != 0 ||
      fcntl(dup2_target, F_GETFD) != 0)
    return fail(26, "EXEC parent flag restoration");

  errno = 0;
  spawned.termination_type = 0xa5;
  spawned.exit_code = 0x5a;
  if (dos32_spawn_wait("MISSING.EXE", "", &spawned) != -1 ||
      errno != ENOENT || spawned.termination_type != 0xa5 ||
      spawned.exit_code != 0x5a ||
      fcntl(close_on_exec_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(mutable_fd, F_GETFD) != FD_CLOEXEC)
    return fail(27, "EXEC failure restoration");

  errno = 0;
  if (dos32_spawn_wait("CHILD.EXE", "", NULL) != -1 || errno != EFAULT)
    return fail(45, "null process status");
  char long_tail[128];
  memset(long_tail, 'x', sizeof(long_tail) - 1);
  long_tail[sizeof(long_tail) - 1] = 0;
  errno = 0;
  spawned.termination_type = 0xa5;
  spawned.exit_code = 0x5a;
  if (dos32_spawn_wait("CHILD.EXE", long_tail, &spawned) != -1 ||
      errno != E2BIG || spawned.termination_type != 0xa5 ||
      spawned.exit_code != 0x5a)
    return fail(46, "long command tail");

  char command[80];
  snprintf(command, sizeof(command), "CHILD.EXE CLOEXEC %d %d %d %d %d",
           close_on_exec_fd, mutable_fd, inherited_fd, duplicated_fd,
           dup2_target);
  if (system(command) == -1)
    return fail(28, "system close-on-exec");
  FILE *cloexec_marker = fopen("CLOEXEC.OK", "r");
  if (!cloexec_marker || fgetc(cloexec_marker) != 'o' ||
      fgetc(cloexec_marker) != 'k' || fclose(cloexec_marker) ||
      unlink("CLOEXEC.OK"))
    return fail(29, "system child inheritance");
  if (fcntl(close_on_exec_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(mutable_fd, F_GETFD) != FD_CLOEXEC ||
      fcntl(inherited_fd, F_GETFD) != 0 || fcntl(duplicated_fd, F_GETFD) != 0 ||
      fcntl(dup2_target, F_GETFD) != 0)
    return fail(30, "system parent flag restoration");
  if (close(dup2_target) || close(duplicated_fd) || close(inherited_fd) ||
      close(mutable_fd) ||
      close(close_on_exec_fd) || unlink("MUTABLE.TMP") ||
      unlink("INHERIT.TMP") || unlink("DUP2.TMP"))
    return fail(31, "close and cleanup");

  if (check_redirected_spawn() != 0)
    return 47;

  int nul_fd = open("NUL", O_RDONLY | O_BINARY);
  if (nul_fd < 0)
    return fail(34, "open NUL");
  int nul_status = fcntl(nul_fd, F_GETFL);
  errno = 0;
  if (fcntl(nul_fd, F_SETFL, nul_status | O_NONBLOCK) != -1 ||
      errno != ENOTSUP || close(nul_fd))
    return fail(35, "character O_NONBLOCK rejection");
  errno = 0;
  if (open("NUL", O_RDONLY | O_BINARY | O_NONBLOCK) != -1 ||
      errno != ENOTSUP)
    return fail(36, "character O_NONBLOCK open rejection");

  int pipefd[2];
  if (pipe(pipefd) != 0)
    return fail(37, "pipe");
  int pipe_status = fcntl(pipefd[0], F_GETFL);
  if (fcntl(pipefd[0], F_SETFL, pipe_status | O_NONBLOCK) != 0 ||
      !(fcntl(pipefd[0], F_GETFL) & O_NONBLOCK) ||
      fcntl(pipefd[0], F_SETFL, pipe_status) != 0 ||
      (fcntl(pipefd[0], F_GETFL) & O_NONBLOCK) || close(pipefd[0]) ||
      close(pipefd[1]))
    return fail(38, "pipe O_NONBLOCK status");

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
