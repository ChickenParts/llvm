// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dirent.h>
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

extern int __llvm_libc_dos_exec_wait(const char *, const char *);

static int fail(int code) {
  printf("DOS32 POPEN FAIL %d errno %d\n", code, errno);
  return code;
}

static int is_spool_name(const char *name) {
  if (strlen(name) != 12 || name[0] != 'R' || name[8] != '.' ||
      strcmp(name + 9, "TMP") != 0)
    return 0;
  for (int i = 1; i != 8; ++i) {
    const char c = name[i];
    if (!((c >= '0' && c <= '9') || (c >= 'A' && c <= 'F')))
      return 0;
  }
  return 1;
}

static int count_spools(void) {
  DIR *dir = opendir(".");
  if (dir == NULL)
    return -1;

  int count = 0;
  struct dirent *entry;
  while ((entry = readdir(dir)) != NULL)
    count += is_spool_name(entry->d_name);

  if (closedir(dir) != 0)
    return -1;
  return count;
}

static int wait_status_from_dos(int raw_status, int *wait_status) {
  if (raw_status < 0 || ((raw_status >> 8) & 0xff) != 0)
    return -1;
  *wait_status = (raw_status & 0xff) << 8;
  return 0;
}

static int child_mode(const char *mode) {
  if (strcmp(mode, "--exit37") == 0)
    return 37;

  if (strcmp(mode, "--stdin-check") == 0) {
    static const char expected[] = "DOS32 POPEN INPUT\n";
    char input[sizeof(expected)] = {};
    const size_t size = fread(input, 1, sizeof(input) - 1, stdin);
    const int extra = fgetc(stdin);
    const int matches = size == sizeof(expected) - 1 && extra == EOF &&
                        memcmp(input, expected, sizeof(expected)) == 0;
    puts(matches ? "DOS32 POPEN STDIN PASS" : "DOS32 POPEN STDIN FAIL");
    return matches ? 37 : 19;
  }

  return 127;
}

static int check_exec_failure_cleanup(void) {
  const int before = count_spools();
  if (before < 0)
    return fail(10);

  errno = 0;
  FILE *reader = popen("ECHO SHOULD-NOT-RUN", "r");
  if (reader != NULL || errno != ENOENT || count_spools() != before)
    return fail(11);

  errno = 0;
  FILE *writer = popen("ECHO SHOULD-NOT-RUN", "w");
  if (writer == NULL)
    return fail(12);
  if (pclose(writer) != -1 || errno != ENOENT || count_spools() != before)
    return fail(13);

  puts("DOS32 POPEN ERROR CLEANUP PASS");
  return 37;
}

static int check_popen(void) {
  const int before = count_spools();
  if (before < 0)
    return fail(20);

  errno = 0;
  if (pclose(NULL) != -1 || errno != EINVAL || count_spools() != before)
    return fail(21);

  errno = 0;
  if (popen("ECHO INVALID-MODE", "r+") != NULL || errno != EINVAL ||
      count_spools() != before)
    return fail(22);

  char long_command[140];
  memset(long_command, 'X', sizeof(long_command) - 1);
  long_command[sizeof(long_command) - 1] = '\0';
  errno = 0;
  if (popen(long_command, "r") != NULL || errno != E2BIG ||
      count_spools() != before)
    return fail(23);

  const char *shell = getenv("COMSPEC");
  if (shell == NULL || shell[0] == '\0')
    return fail(24);
  const int raw_child_status =
      __llvm_libc_dos_exec_wait(shell, " /C POPNTEST.EXE --exit37");
  int expected_status;
  if (wait_status_from_dos(raw_child_status, &expected_status) != 0)
    return fail(25);

  fputs("DOS32 POPEN PARENT BEFORE", stdout);
  FILE *reader = popen("ECHO DOS32 POPEN READ PASS", "r");
  if (reader == NULL)
    return fail(26);
  char line[128];
  int found = 0;
  while (fgets(line, sizeof(line), reader) != NULL)
    found |= strstr(line, "DOS32 POPEN READ PASS") != NULL;
  const int read_status = pclose(reader);
  if (!found || read_status != 0 || count_spools() != before)
    return fail(27);

  FILE *status_reader = popen("POPNTEST.EXE --exit37", "r");
  if (status_reader == NULL)
    return fail(28);
  if (pclose(status_reader) != expected_status || count_spools() != before)
    return fail(29);

  FILE *writer = popen("POPNTEST.EXE --stdin-check", "w");
  if (writer == NULL || fputs("DOS32 POPEN INPUT\n", writer) < 0)
    return fail(30);
  const int write_status = pclose(writer);
  if (write_status != expected_status || count_spools() != before)
    return fail(31);

  printf("DOS32 POPEN STATUS %04X\n", (unsigned)expected_status);
  puts(" DOS32 POPEN PARENT AFTER");
  return 37;
}

int main(int argc, char **argv) {
  if (argc == 2 && strcmp(argv[1], "--exit37") == 0)
    return child_mode(argv[1]);
  if (argc == 2 && strcmp(argv[1], "--stdin-check") == 0)
    return child_mode(argv[1]);
  if (argc == 2 && strcmp(argv[1], "--exec-fail") == 0)
    return check_exec_failure_cleanup();
  return check_popen();
}
