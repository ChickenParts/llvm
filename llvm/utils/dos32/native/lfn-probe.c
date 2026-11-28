// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <fcntl.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#ifndef __DJGPP__
#include <ctype.h>
#include <errno.h>
#include <stdio.h>

extern int __llvm_libc_dos_chdir(const char *);
extern int __llvm_libc_dos_exec_wait(const char *, const char *);
extern int __llvm_libc_dos_mkdir(const char *);
extern int __llvm_libc_dos_rename(const char *, const char *);
extern int __llvm_libc_dos_true_name(const char *, char *, size_t);

static int equal_dos_path(const char *Left, const char *Right) {
  while (*Left && *Right &&
         toupper((unsigned char)*Left) == toupper((unsigned char)*Right)) {
    ++Left;
    ++Right;
  }
  return *Left == *Right;
}

static int write_file(const char *Path, int Flags, const char *Data) {
  int Fd = open(Path, Flags | O_WRONLY | O_BINARY, S_IRUSR | S_IWUSR);
  if (Fd < 0)
    return 0;
  size_t Size = strlen(Data);
  int Good = write(Fd, Data, Size) == (ssize_t)Size;
  return close(Fd) == 0 && Good;
}

static int check_mutations(void) {
  const char First[] = "DeepName Created One.txt";
  const char Second[] = "DeepName Created Two.txt";
  const char Renamed[] = "DeepName Renamed One.txt";
  const char Temporary[] = "DeepName Remove Me.txt";
  int Create = O_CREAT | O_EXCL;
  if (!write_file(First, Create, "A") || !write_file(Second, Create, "before"))
    return 24;
  int Duplicate = open(First, Create | O_WRONLY, S_IRUSR | S_IWUSR);
  if (Duplicate >= 0) {
    close(Duplicate);
    return 25;
  }
  if (errno != EEXIST || !write_file(First, O_APPEND, "BC") ||
      !write_file(Second, O_TRUNC, "4Z"))
    return 25;

  struct stat Status;
  if (__llvm_libc_dos_rename(First, Renamed) != 0 ||
      stat(First, &Status) != -1 || errno != ENOENT ||
      stat(Renamed, &Status) != 0 || Status.st_size != 3 ||
      !S_ISREG(Status.st_mode))
    return 26;

  char Canonical[260];
  if (__llvm_libc_dos_true_name(Renamed, Canonical, sizeof(Canonical)) != 0 ||
      !equal_dos_path(Canonical, "A:\\DeepName Renamed One.txt"))
    return 27;
  if (!write_file(Temporary, Create, "discard") || unlink(Temporary) != 0 ||
      stat(Temporary, &Status) != -1 || errno != ENOENT)
    return 28;

  const char Directory[] = "DeepName Child Folder";
  const char Inner[] = "Nested File.txt";
  const char Child[] = "A:\\DeepName Child Folder\\Child Program.exe";
  if (__llvm_libc_dos_mkdir(Directory) != 0 ||
      __llvm_libc_dos_chdir(Directory) != 0 ||
      !getcwd(Canonical, sizeof(Canonical)) ||
      !equal_dos_path(Canonical, "A:\\DeepName Child Folder") ||
      !write_file(Inner, Create, "data") || stat(Inner, &Status) != 0 ||
      Status.st_size != 4 || unlink(Inner) != 0)
    return 29;

  if (__llvm_libc_dos_rename("A:\\CHILD.EXE", Child) != 0 ||
      __llvm_libc_dos_exec_wait(Child, " CHILD") != 37 || unlink(Child) != 0 ||
      __llvm_libc_dos_exec_wait(Child, " CHILD") != -1 || errno != ENOENT)
    return 30;
  if (__llvm_libc_dos_chdir("A:\\") != 0 || remove(Directory) != 0)
    return 29;
  return 37;
}
#endif

int main(int Argc, char **Argv) {
  int UseAlias = Argc > 1 && strcmp(Argv[1], "SHORT") == 0;
#ifdef __DJGPP__
  if (!UseAlias && !_use_lfn("A:\\"))
    return 23;
#else
  if (Argc > 1 && strcmp(Argv[1], "MUTATE") == 0)
    return check_mutations();
  if (Argc > 1 && strcmp(Argv[1], "CHILD") == 0)
    return 37;
  struct stat Directory;
  if (stat(".", &Directory) != 0 || !S_ISDIR(Directory.st_mode))
    return 31;
#endif

  const char *Path = UseAlias ? "DEEPNA~1.TXT" : "DeepName Control.txt";
  int Fd = open(Path, O_RDONLY | O_BINARY);
  if (Fd < 0)
    return 20;
  char Bytes[2];
  int Good = read(Fd, Bytes, sizeof(Bytes)) == sizeof(Bytes) &&
             Bytes[0] == 'Y' && Bytes[1] == '\n';
  struct stat Status;
  Good = Good && stat(Path, &Status) == 0 && S_ISREG(Status.st_mode) &&
         Status.st_size == sizeof(Bytes);
  return close(Fd) == 0 && Good ? 37 : 21;
}
