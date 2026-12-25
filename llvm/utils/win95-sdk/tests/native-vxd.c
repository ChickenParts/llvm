// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <direct.h>
#include <stdio.h>
#include <windows.h>

static int run(const char *tool, const char *arguments) {
  char path[MAX_PATH], command[1024];
  snprintf(path, sizeof(path), "CMROOT\\BIN\\%s.EXE", tool);
  snprintf(command, sizeof(command), "\"%s\" %s", path, arguments);
  SECURITY_ATTRIBUTES attributes = {sizeof(attributes), NULL, TRUE};
  HANDLE output = CreateFileA("CHILD.LOG", GENERIC_WRITE,
                              FILE_SHARE_READ | FILE_SHARE_WRITE, &attributes,
                              CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, NULL);
  if (output == INVALID_HANDLE_VALUE)
    return 0;
  STARTUPINFOA startup = {sizeof(startup)};
  startup.dwFlags = STARTF_USESTDHANDLES;
  startup.hStdInput = GetStdHandle(STD_INPUT_HANDLE);
  startup.hStdOutput = startup.hStdError = output;
  PROCESS_INFORMATION process;
  printf("Running %s %s\n", tool, arguments);
  fflush(stdout);
  DWORD code = 1;
  BOOL started = CreateProcessA(path, command, NULL, NULL, TRUE, 0, NULL, NULL,
                                &startup, &process);
  if (started) {
    if (WaitForSingleObject(process.hProcess, INFINITE) == WAIT_OBJECT_0)
      GetExitCodeProcess(process.hProcess, &code);
    CloseHandle(process.hThread);
    CloseHandle(process.hProcess);
  }
  CloseHandle(output);
  FILE *log = fopen("CHILD.LOG", "rb");
  if (log) {
    int ch;
    while ((ch = fgetc(log)) != EOF)
      putchar(ch);
    fclose(log);
  }
  printf("Exit=%lu\n", code);
  return started && code == 0;
}

static int equal_files(const char *left, const char *right) {
  FILE *a = fopen(left, "rb"), *b = fopen(right, "rb");
  int equal = a && b;
  if (equal) {
    int x, y;
    do {
      x = fgetc(a);
      y = fgetc(b);
    } while (x == y && x != EOF);
    equal = x == y && !ferror(a) && !ferror(b);
  }
  if (a)
    fclose(a);
  if (b)
    fclose(b);
  return equal;
}

int main(void) {
  char directory[MAX_PATH];
  DWORD length = GetModuleFileNameA(NULL, directory, sizeof(directory));
  if (!length || length >= sizeof(directory))
    return 1;
  while (length && directory[length - 1] != '\\' && directory[length - 1] != '/')
    --length;
  directory[length] = '\0';
  if (_chdir(directory))
    return 2;

#ifdef WIN95_NATIVE_FIXED_LE
  if (!run("LD.LLD", "-m elf_i386 -T CMROOT\\KERNEL.LD --oformat=le "
                     "-o VMM32.VXD @CMROOT\\OBJECTS.RSP") ||
      !equal_files("VMM32.VXD", "CMROOT\\KERNEL.REF"))
    return 3;
  if (!run("LD.LLD", "-m elf_i386 -T CMROOT\\KERNEL.LD "
                     "-o KERNEL.ELF @CMROOT\\OBJECTS.RSP") ||
      !equal_files("KERNEL.ELF", "CMROOT\\ELF.REF"))
    return 4;
  puts("WIN95_NATIVE_FIXED_LE_OK 37");
#else
  if (!run("CLANG", "--target=i386-none-elf -march=i386 -fintegrated-cc1 "
                    "-ffreestanding -nostdinc -fno-stack-protector "
                    "-fno-unwind-tables -fno-asynchronous-unwind-tables "
                    "-Oz -x c -c CMROOT\\ELF.C -o ELF32.O") ||
      !run("LD.LLD", "-m elf_i386 -e probe -Ttext=0x100 --image-base=0 --oformat=binary "
                     "-o ELF32.BIN ELF32.O") ||
      !equal_files("ELF32.BIN", "CMROOT\\ELF32.REF"))
    return 3;
  if (!run("CLANG", "--target=ia16-none-elf -march=8086 -fintegrated-cc1 "
                    "-ffreestanding -nostdinc -fno-stack-protector "
                    "-fno-unwind-tables -fno-asynchronous-unwind-tables "
                    "-Oz -x c -c CMROOT\\ELF.C -o ELF16.O") ||
      !run("LD.LLD", "-m elf_ia16 -e probe -Ttext=0x100 --image-base=0 --oformat=binary "
                     "-o ELF16.BIN ELF16.O") ||
      !equal_files("ELF16.BIN", "CMROOT\\ELF16.REF"))
    return 4;

  if (!run("CLANG", "--target=i386-pc-windows-gnu -march=i386 -fintegrated-cc1 "
                    "-ffreestanding -nostdinc -fno-builtin -fno-stack-protector "
                    "-fno-addrsig -Oz -x c -c CMROOT\\DRIVER.C -o DRIVER.OBJ") ||
      !run("CLANG", "--target=i386-pc-windows-gnu -march=i386 -fintegrated-cc1 "
                    "-x assembler -c CMROOT\\CONTROL.S -o CONTROL.OBJ") ||
      !run("LLD-LINK", "/machine:x86 /vxd /nodefaultlib /def:CMROOT\\DRIVER.DEF "
                       "/out:LLVMTEST.VXD DRIVER.OBJ CONTROL.OBJ") ||
      !equal_files("LLVMTEST.VXD", "CMROOT\\DRIVER.REF"))
    return 5;

  // Dynamic VxDs are found in the Win95 system directory. Keep the original
  // native-link output for byte comparison and load an identical copy.
  char system[MAX_PATH], destination[MAX_PATH];
  length = GetSystemDirectoryA(system, sizeof(system));
  if (!length || length >= sizeof(system))
    return 6;
  int written = snprintf(destination, sizeof(destination), "%s\\LLVMTEST.VXD",
                         system);
  if (written < 0 || (unsigned)written >= sizeof(destination) ||
      !CopyFileA("LLVMTEST.VXD", destination, FALSE))
    return 6;
  HANDLE device = CreateFileA("\\\\.\\LLVMTEST.VXD", 0, 0, NULL, 0,
                              FILE_FLAG_DELETE_ON_CLOSE, NULL);
  if (device == INVALID_HANDLE_VALUE) {
    printf("VxD open failed: %lu\n", GetLastError());
    return 6;
  }
  DWORD input = 0x12345678, output = 0, returned = 0;
  BOOL valid = DeviceIoControl(device, 37, &input, sizeof(input), &output,
                               sizeof(output), &returned, NULL);
  CloseHandle(device);
  if (!valid || returned != 4 || output != (input ^ 0x03860025)) {
    printf("VxD result: %lu %lu %08lx\n", (DWORD)valid, returned, output);
    return 7;
  }
  puts("WIN95_NATIVE_VXD_OK 37");
#endif
  return 37;
}
