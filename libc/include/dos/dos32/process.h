// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef LLVM_LIBC_DOS32_PROCESS_H
#define LLVM_LIBC_DOS32_PROCESS_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

enum dos32_process_termination_type {
  DOS32_PROCESS_TERMINATION_NORMAL = 0,
  DOS32_PROCESS_TERMINATION_CTRL_C = 1,
  DOS32_PROCESS_TERMINATION_CRITICAL_ERROR = 2,
  DOS32_PROCESS_TERMINATION_TSR = 3,
};

typedef struct dos32_process_status {
  /* Raw DOS INT 21h/AH=4Dh termination type (returned in AH). */
  uint8_t termination_type;
  /* Raw DOS child exit status (returned in AL). */
  uint8_t exit_code;
} dos32_process_status;

/*
 * Run the executable at path synchronously using DOS EXEC, without a shell.
 * command_tail is raw PSP command-tail text: it excludes the length byte and
 * trailing carriage return, and may contain at most 126 bytes. Include any
 * leading space and quoting required by the child; no parsing or escaping is
 * performed by this function. Empty command tails are allowed.
 *
 * DOS inherits the original environment block captured at program startup;
 * changes made through environ are not copied. File handles are inherited
 * except descriptors marked FD_CLOEXEC. Redirect a child standard stream by
 * using dup2 to change the corresponding descriptor before this call, then
 * restore it afterward. Such descriptor changes are process-global, so
 * serialize redirection and this call against other threads. DOS handle-count
 * and sharing rules still apply.
 *
 * Return 0 when EXEC succeeds, including when the child terminates abnormally;
 * status then contains the exact DOS termination type and exit code. Return
 * -1 and set errno if arguments are invalid or DOS cannot load the child. On
 * error, status is unchanged. On success, errno is unchanged.
 */
int dos32_spawn_wait(const char *path, const char *command_tail,
                     dos32_process_status *status);

#ifdef __cplusplus
}
#endif

#endif // LLVM_LIBC_DOS32_PROCESS_H
