// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "config/dos/app.h"
#include "src/errno/program_invocation_name.h"
#include "src/errno/program_invocation_short_name.h"
#include "src/stdlib/_Exit.h"
#include "src/stdlib/atexit.h"
#include "src/stdlib/exit.h"
#include "src/stdlib/malloc.h"
#include "src/unistd/environ.h"
#include "startup.h"
#include "startup/baremetal/fini.h"
#include "startup/baremetal/init.h"

#include <stddef.h>
#include <stdint.h>

extern "C" int dos_main(int argc, char **argv, char **envp) asm("main");
extern "C" uint16_t __llvm_libc_dos_environment_segment;
extern "C" void __llvm_libc_dos_signal_initialize(void);
extern "C" {
uint32_t __llvm_libc_dos_image_handle;
uint16_t __llvm_libc_dos_parent_psp;
uint16_t __llvm_libc_dos_environment_size;
}

namespace LIBC_NAMESPACE_DECL {
AppProperties app{};

namespace {

struct StartupInfo {
  uint16_t path_offset;
  uint16_t environment_size;
  uint16_t environment_segment;
  char tail[DOS32_PSP_TAIL_SIZE];
  uint16_t image_handle_low;
  uint16_t image_handle_high;
  uint16_t parent_psp;
};

static_assert(sizeof(StartupInfo) == 12 + DOS32_PSP_TAIL_SIZE);

bool isSeparator(char c) { return c == ' ' || c == '\t'; }

// Split the PSP command tail in place. An even run of backslashes before
// a quote leaves the quote as a delimiter. An odd run escapes the quote.
int parseArgs(char *read, char **argv) {
  char *write = read;
  int argc = 1;
  while (*read) {
    while (isSeparator(*read))
      ++read;
    if (!*read)
      break;

    argv[argc++] = write;
    bool quoted = false;
    while (*read && (quoted || !isSeparator(*read))) {
      unsigned slashes = 0;
      while (*read == '\\') {
        ++slashes;
        ++read;
      }
      if (*read == '"') {
        for (unsigned i = 0; i < slashes / 2; ++i)
          *write++ = '\\';
        if (slashes % 2)
          *write++ = '"';
        else
          quoted = !quoted;
        ++read;
      } else {
        for (unsigned i = 0; i < slashes; ++i)
          *write++ = '\\';
        if (*read && (quoted || !isSeparator(*read)))
          *write++ = *read++;
      }
    }

    // Advance first so a terminator written over a delimiter is harmless.
    while (isSeparator(*read))
      ++read;
    *write++ = '\0';
  }
  argv[argc] = nullptr;
  return argc;
}

} // namespace

extern "C" [[noreturn]] void __llvm_libc_dos_start(uint32_t info_offset) {
  StartupInfo info;
  size_t info_size = sizeof(info);
  auto *info_destination = &info;
  asm volatile("rep movsb %%fs:(%%esi), %%es:(%%edi)"
               : "+S"(info_offset), "+D"(info_destination), "+c"(info_size)
               :
               : "memory");
  __llvm_libc_dos_environment_segment = info.environment_segment;
  __llvm_libc_dos_environment_size = info.environment_size;
  __llvm_libc_dos_parent_psp = info.parent_psp;
  __llvm_libc_dos_image_handle =
      (uint32_t{info.image_handle_high} << 16) | info.image_handle_low;

  const auto length = static_cast<unsigned char>(info.tail[0]);
  if (length > sizeof(info.tail) - 2 || info.tail[length + 1] != '\r')
    LIBC_NAMESPACE::_Exit(126);
  for (unsigned i = 1; i <= length; ++i)
    if (info.tail[i] == '\0' || info.tail[i] == '\r')
      LIBC_NAMESPACE::_Exit(126);
  info.tail[length + 1] = '\0';

  // The loader already bounded the environment and pathname in real mode.
  auto *environment =
      static_cast<char *>(LIBC_NAMESPACE::malloc(info.environment_size));
  if (!environment)
    LIBC_NAMESPACE::_Exit(126);
  auto *env_destination = environment;
  size_t env_size = info.environment_size;
  unsigned env_offset = 0;
  asm volatile("rep movsb %%gs:(%%esi), %%es:(%%edi)"
               : "+S"(env_offset), "+D"(env_destination), "+c"(env_size)
               :
               : "memory");

  size_t entries = 0;
  for (const char *p = environment; *p; ++entries)
    while (*p++)
      ;

  auto **envp = static_cast<char **>(
      LIBC_NAMESPACE::malloc((entries + 1) * sizeof(char *)));
  if (!envp)
    LIBC_NAMESPACE::_Exit(126);
  char *entry = environment;
  for (size_t i = 0; i < entries; ++i) {
    envp[i] = entry;
    while (*entry++)
      ;
  }
  envp[entries] = nullptr;
  app.env_ptr = reinterpret_cast<uintptr_t *>(envp);
  environ = envp;
  __llvm_libc_dos_signal_initialize();

  // At most 63 single-byte arguments separated by single spaces fit in
  // the tail. Provide room for argv[0] and the terminating null pointer.
  char *argv[DOS32_PSP_TAIL_SIZE / 2 + 1];
  argv[0] = environment + info.path_offset;
  program_invocation_name = argv[0];
  program_invocation_short_name = argv[0];
  for (char *p = argv[0]; *p; ++p)
    if (*p == '\\' || *p == '/' || *p == ':')
      program_invocation_short_name = p + 1;
  const int argc = parseArgs(info.tail + 1, argv);
  // Register finalizers first so C++ destructors and atexit callbacks run
  // before the fini array, including when a constructor calls exit.
  if (LIBC_NAMESPACE::atexit(__libc_fini_array) != 0)
    LIBC_NAMESPACE::_Exit(126);
  __libc_init_array();
  LIBC_NAMESPACE::exit(dos_main(argc, argv, envp));
}

} // namespace LIBC_NAMESPACE_DECL
