// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static volatile sig_atomic_t delivered_signal;

static void on_term(int signum) { delivered_signal = signum; }

#define PROGRESS(message) ((void)write(1, message, sizeof(message) - 1))

int main(void) {
  if (getuid() != 0 || geteuid() != 0 || getgid() != 0 || getegid() != 0)
    return 41;

  const char *expected_login = getenv("USERNAME");
  if (!expected_login || !*expected_login)
    expected_login = getenv("USER");
  errno = 0;
  char *login = getlogin();
  if (expected_login && *expected_login) {
    if (!login || strcmp(login, expected_login) != 0)
      return 42;
  } else if (login || errno != ENXIO) {
    return 43;
  }
  PROGRESS("identity and login checked\n");

  mode_t old_mask = umask(0222);
  if (old_mask != 0022)
    return 44;
  int fd = open("RUID.TMP", O_CREAT | O_EXCL | O_WRONLY, (mode_t)0666);
  if (fd < 0)
    return 45;
  if (close(fd) != 0)
    return 46;
  PROGRESS("creation checked\n");

  struct stat st;
  if (stat("RUID.TMP", &st) != 0 || (st.st_mode & 0222) != 0 ||
      st.st_uid != 0 || st.st_gid != 0)
    return 47;
  if (umask(0) != 0222)
    return 48;
  PROGRESS("file mode and umask checked\n");

  if (umask(0222) != 0 || mkdir("RUIDDIR", 0777) != 0 ||
      stat("RUIDDIR", &st) != 0 || !S_ISDIR(st.st_mode) ||
      (st.st_mode & 0222) != 0)
    return 59;
  if (umask(0) != 0222 || chmod("RUIDDIR", 0777) != 0 || rmdir("RUIDDIR") != 0)
    return 60;
  PROGRESS("directory mode checked\n");

  if (chmod("RUID.TMP", 0666) != 0 || stat("RUID.TMP", &st) != 0 ||
      (st.st_mode & 0222) == 0)
    return 49;
  PROGRESS("chmod checked\n");
  if (chown("RUID.TMP", 0, 0) != 0)
    return 50;
  errno = 0;
  if (chown("RUID.TMP", 1, 0) != -1 || errno != ENOTSUP)
    return 51;
  errno = 0;
  if (chown("NO-RUID.TMP", 0, 0) != -1 || errno != ENOENT)
    return 52;
  PROGRESS("chown checked\n");

  pid_t self = (pid_t)getpid();
  errno = 0;
  if (kill(self + 1, SIGTERM) != -1 || errno != ESRCH)
    return 53;
  errno = 0;
  if (kill(0, SIGTERM) != -1 || errno != ENOTSUP)
    return 54;
  errno = 0;
  if (kill(self, NSIG) != -1 || errno != EINVAL)
    return 55;
  if (signal(SIGTERM, on_term) == SIG_ERR || kill(self, SIGTERM) != 0 ||
      delivered_signal != SIGTERM)
    return 56;
  if (kill(self, 0) != 0)
    return 57;
  PROGRESS("kill checked\n");

  if (unlink("RUID.TMP") != 0 || puts("DOS32 Ruby identity PASS") < 0)
    return 58;
  return 37;
}
