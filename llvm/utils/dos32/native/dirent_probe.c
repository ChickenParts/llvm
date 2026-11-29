// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dirent.h>
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define REQUIRE(condition)                                                     \
  do {                                                                         \
    if (!(condition)) {                                                        \
      printf("DOS32 DIRENT FAIL %d\n", __LINE__);                              \
      return 1;                                                                \
    }                                                                          \
  } while (0)

static int fail_errno(void) {
  printf("DOS32 DIRENT ERRNO %d\n", errno);
  return 1;
}

static int create_file(const char *path) {
  FILE *file = fopen(path, "wb");
  if (!file)
    return 0;
  const int result = fputs("entry\n", file) >= 0 && fclose(file) == 0;
  return result;
}

static int check_directory_streams(void) {
  DIR *left = opendir("A:\\DIRA");
  DIR *right = opendir("A:\\DIRB");
  REQUIRE(left && right);

  int left_done = 0;
  int right_done = 0;
  int left_dot = 0;
  int left_dotdot = 0;
  int right_dot = 0;
  int right_dotdot = 0;
  int left_file = 0;
  int right_file = 0;
  while (!left_done || !right_done) {
    if (!left_done) {
      errno = 0;
      struct dirent *entry = readdir(left);
      if (!entry) {
        if (errno)
          return fail_errno();
        left_done = 1;
      } else if (strcmp(entry->d_name, ".") == 0) {
        left_dot = entry->d_type == DT_DIR;
      } else if (strcmp(entry->d_name, "..") == 0) {
        left_dotdot = entry->d_type == DT_DIR;
      } else if (strcmp(entry->d_name, "ONE.TXT") == 0) {
        left_file = entry->d_type == DT_REG;
      } else if (strcmp(entry->d_name, "TWO.TXT") == 0) {
        return 1;
      }
    }
    if (!right_done) {
      errno = 0;
      struct dirent *entry = readdir(right);
      if (!entry) {
        if (errno)
          return fail_errno();
        right_done = 1;
      } else if (strcmp(entry->d_name, ".") == 0) {
        right_dot = entry->d_type == DT_DIR;
      } else if (strcmp(entry->d_name, "..") == 0) {
        right_dotdot = entry->d_type == DT_DIR;
      } else if (strcmp(entry->d_name, "TWO.TXT") == 0) {
        right_file = entry->d_type == DT_REG;
      } else if (strcmp(entry->d_name, "ONE.TXT") == 0) {
        return 1;
      }
    }
  }

  REQUIRE(left_dot && left_dotdot && left_file);
  REQUIRE(right_dot && right_dotdot && right_file);
  REQUIRE(closedir(left) == 0);
  REQUIRE(closedir(right) == 0);
  return 0;
}

static int check_cursor(void) {
  DIR *dir = opendir("A:\\DIRA");
  REQUIRE(dir);
  REQUIRE(telldir(dir) == 0);

  struct dirent *entry = readdir(dir);
  REQUIRE(entry);
  char first[260];
  strcpy(first, entry->d_name);
  REQUIRE(telldir(dir) == 1);

  entry = readdir(dir);
  REQUIRE(entry);
  char second[260];
  strcpy(second, entry->d_name);
  REQUIRE(telldir(dir) == 2);

  seekdir(dir, 1);
  entry = readdir(dir);
  REQUIRE(entry && strcmp(entry->d_name, second) == 0);

  rewinddir(dir);
  REQUIRE(telldir(dir) == 0);
  entry = readdir(dir);
  REQUIRE(entry && strcmp(entry->d_name, first) == 0);
  REQUIRE(closedir(dir) == 0);
  return 0;
}

static int check_empty_and_errors(void) {
  DIR *empty = opendir("A:\\EMPTY");
  REQUIRE(empty);
  int count = 0;
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(empty);
    if (!entry) {
      REQUIRE(errno == 0);
      break;
    }
    ++count;
  }
  REQUIRE(count >= 2);
  REQUIRE(closedir(empty) == 0);

  errno = 0;
  REQUIRE(opendir("A:\\MISSING") == 0);
  REQUIRE(errno == ENOENT);

  errno = 0;
  REQUIRE(opendir("A:\\NOTDIR.TXT") == 0);
  REQUIRE(errno == ENOTDIR);
  return 0;
}

static int check_dot_and_roots(void) {
  DIR *current = opendir(".");
  REQUIRE(current);
  int found_current = 0;
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(current);
    if (!entry) {
      REQUIRE(errno == 0);
      break;
    }
    if (strcmp(entry->d_name, "DIRA") == 0 && entry->d_type == DT_DIR)
      found_current = 1;
  }
  REQUIRE(found_current);
  REQUIRE(closedir(current) == 0);

  struct stat root_stat;
  REQUIRE(lstat("A:\\/", &root_stat) == 0 && S_ISDIR(root_stat.st_mode));
  FILE *file = fopen("A:\\/DIRA/ONE.TXT", "rb");
  REQUIRE(file && fclose(file) == 0);

  const char *roots[] = {"A:\\", "B:\\"};
  for (unsigned i = 0; i < sizeof(roots) / sizeof(roots[0]); ++i) {
    DIR *root = opendir(roots[i]);
    REQUIRE(root);
    int count = 0;
    for (;;) {
      errno = 0;
      struct dirent *entry = readdir(root);
      if (!entry) {
        REQUIRE(errno == 0);
        break;
      }
      ++count;
      if (strcmp(roots[i], "A:\\") == 0 && strcmp(entry->d_name, "DIRA") == 0)
        REQUIRE(entry->d_type == DT_DIR);
    }
    REQUIRE(count > 0);
    REQUIRE(closedir(root) == 0);
  }
  return 0;
}

static int check_search_cleanup(void) {
  for (int i = 0; i < 160; ++i) {
    DIR *dir = opendir("A:\\DIRA");
    REQUIRE(dir);
    REQUIRE(readdir(dir));
    REQUIRE(closedir(dir) == 0);
  }
  DIR *dir = opendir("A:\\DIRA");
  REQUIRE(dir);
  REQUIRE(readdir(dir));
  REQUIRE(closedir(dir) == 0);
  return 0;
}

static int check_path_pinning_and_drives(void) {
  DIR *dir = opendir("A:\\DIRA");
  REQUIRE(dir);

  REQUIRE(chdir("B:\\") == 0);
  char cwd[260];
  REQUIRE(getcwd(cwd, sizeof(cwd)) == cwd);
  REQUIRE(cwd[0] == 'B' && cwd[1] == ':' && cwd[2] == '\\');

  int found_one = 0;
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (!entry) {
      REQUIRE(errno == 0);
      break;
    }
    if (strcmp(entry->d_name, "ONE.TXT") == 0)
      found_one = 1;
    REQUIRE(strcmp(entry->d_name, "TWO.TXT") != 0);
  }
  REQUIRE(found_one);
  REQUIRE(closedir(dir) == 0);

  REQUIRE(chdir("A:\\DIRB") == 0);
  REQUIRE(getcwd(cwd, sizeof(cwd)) == cwd);
  REQUIRE(cwd[0] == 'A' && cwd[1] == ':' && cwd[2] == '\\');
  REQUIRE(strstr(cwd, "DIRB") != 0);
  REQUIRE(chdir("A:\\") == 0);
  return 0;
}

static int check_rmdir_is_directory_only(void) {
  errno = 0;
  REQUIRE(rmdir("A:\\DIRA\\ONE.TXT") == -1);
  FILE *file = fopen("A:\\DIRA\\ONE.TXT", "rb");
  REQUIRE(file);
  REQUIRE(fclose(file) == 0);
  return 0;
}

static int check_lfn_names(void) {
  REQUIRE(mkdir("A:\\Long Directory Name", 0777) == 0);
  REQUIRE(create_file("A:\\Long Directory Name\\Long File Name.txt"));
  DIR *dir = opendir("A:\\Long Directory Name");
  REQUIRE(dir);
  int found = 0;
  for (;;) {
    errno = 0;
    struct dirent *entry = readdir(dir);
    if (!entry) {
      REQUIRE(errno == 0);
      break;
    }
    if (strcmp(entry->d_name, "Long File Name.txt") == 0)
      found = 1;
  }
  REQUIRE(found);
  REQUIRE(closedir(dir) == 0);
  REQUIRE(remove("A:\\Long Directory Name\\Long File Name.txt") == 0);
  REQUIRE(rmdir("A:\\Long Directory Name") == 0);
  return 0;
}

int main(int argc, char **argv) {
  REQUIRE(chdir("A:\\") == 0);
  REQUIRE(mkdir("DIRA", 0777) == 0);
  REQUIRE(mkdir("DIRB", 0777) == 0);
  REQUIRE(mkdir("EMPTY", 0777) == 0);
  REQUIRE(create_file("DIRA\\ONE.TXT"));
  REQUIRE(create_file("DIRB\\TWO.TXT"));
  REQUIRE(create_file("NOTDIR.TXT"));

  REQUIRE(check_directory_streams() == 0);
  REQUIRE(check_cursor() == 0);
  REQUIRE(check_empty_and_errors() == 0);
  REQUIRE(check_dot_and_roots() == 0);
  REQUIRE(check_search_cleanup() == 0);
  REQUIRE(check_path_pinning_and_drives() == 0);
  REQUIRE(check_rmdir_is_directory_only() == 0);
  if (argc > 1 && strcmp(argv[1], "LFN") == 0)
    REQUIRE(check_lfn_names() == 0);

  REQUIRE(remove("DIRA\\ONE.TXT") == 0);
  REQUIRE(remove("DIRB\\TWO.TXT") == 0);
  REQUIRE(remove("NOTDIR.TXT") == 0);
  REQUIRE(rmdir("DIRA") == 0);
  REQUIRE(rmdir("DIRB") == 0);
  REQUIRE(rmdir("EMPTY") == 0);
  puts("DOS32 DIRENT PASS");
  return 37;
}
