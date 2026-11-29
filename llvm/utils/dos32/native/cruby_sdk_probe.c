// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>

extern int __llvm_libc_dos_get_psp(void);

static volatile sig_atomic_t Deliveries;

static void handle_term(int signo) {
  if (signo == SIGTERM)
    ++Deliveries;
}

static int check_signals(void) {
  sigset_t blocked, original;
  struct sigaction action = {0}, previous;
  action.sa_handler = handle_term;
  if (sigemptyset(&action.sa_mask) || sigaction(SIGTERM, &action, &previous) ||
      sigemptyset(&blocked) || sigaddset(&blocked, SIGTERM) ||
      sigprocmask(SIG_BLOCK, &blocked, &original))
    return 10;
  if (raise(SIGTERM) || Deliveries != 0 ||
      sigprocmask(SIG_SETMASK, &original, 0) || Deliveries != 1)
    return 11;
  if (sigaction(SIGTERM, &previous, 0))
    return 12;
  return 0;
}

static int check_file_permissions(void) {
  const char *path = "MODE.TXT";
  unlink(path);
  if (access(path, F_OK) != -1 || errno != ENOENT)
    return 20;
  int fd = open(path, O_CREAT | O_EXCL | O_RDWR | O_BINARY, 0666);
  if (fd < 0 || access(path, R_OK | W_OK) || write(fd, "x", 1) != 1)
    return 21;
  const int alias = dup(fd);
  const int reader = open(path, O_RDONLY | O_BINARY);
  if (alias < 0 || reader < 0 || fchmod(alias, 0444) || access(path, R_OK) ||
      access(path, W_OK) != -1 || errno != EACCES)
    return 22;
  if (close(alias) || close(fd))
    return 23;
  struct stat current;
  if (stat(path, &current) || (current.st_mode & 0222) ||
      lseek(reader, 0, SEEK_CUR) != 0 || close(reader))
    return 24;
  fd = open(path, O_RDONLY | O_BINARY);
  if (fd < 0 || fchmod(fd, 0666) || close(fd) || access(path, W_OK))
    return 25;
  if (fchmod(-1, 0666) != -1 || errno != EBADF || unlink(path))
    return 26;
  return 0;
}

int main(void) {
  const pid_t pid = getpid();
  if (pid <= 0 || pid != getpid() || pid != __llvm_libc_dos_get_psp())
    return 1;
  int status = check_file_permissions();
  if (!status)
    status = check_signals();
  if (status) {
    printf("DOS32 CRUBY SDK FAIL %d errno %d\n", status, errno);
    return status;
  }
  puts("DOS32 CRUBY SDK PASS");
  return 37;
}
