/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach.h>
#include <stdio.h>

#ifdef NEXTSTEP_LEGACY_MACH_DIAGNOSTICS
/* NeXTSTEP 3.1's public libc.h declares this exact interface. Keep the
 * diagnostic independent of that legacy header, whose abort declaration
 * conflicts with the ANSI stdlib declaration. */
extern int write(int fd, const void *buffer, int count);
#define DIAG(message) ((void)write(1, message, sizeof(message) - 1))
#else
#define DIAG(message) ((void)0)
#endif

/* Supplied by the pinned libc-34.1 compatibility archive. */
extern port_set_name_t PORT_ENABLED;
kern_return_t port_enable(task_t task, port_name_t port_name);
kern_return_t port_disable(task_t task, port_name_t port_name);

static int checks;
static int failures;

#define CHECK(label, condition)                                                \
  do {                                                                         \
    ++checks;                                                                  \
    DIAG("diag: before CHECK condition\n");                                   \
    if (condition) {                                                           \
      DIAG("diag: PASS printf enter\n");                                      \
      printf("PASS %s\n", label);                                            \
      DIAG("diag: PASS printf return\n");                                     \
    } else {                                                                   \
      ++failures;                                                              \
      DIAG("diag: FAIL printf enter\n");                                     \
      printf("FAIL %s\n", label);                                            \
      DIAG("diag: FAIL printf return\n");                                    \
    }                                                                          \
    DIAG("diag: CHECK complete\n");                                          \
  } while (0)

static int port_is_in_set(task_t task, port_name_t port,
                          port_set_name_t expected_set) {
  port_set_name_t enabled;
  int message_count;
  int backlog;
  boolean_t ownership;
  boolean_t receive_rights;
  kern_return_t result;

  enabled = PORT_NULL;
  message_count = 0;
  backlog = 0;
  ownership = 0;
  receive_rights = 0;
  DIAG("diag: port_status call enter\n");
  result = port_status(task, port, &enabled, &message_count, &backlog,
                       &ownership, &receive_rights);
  DIAG("diag: port_status call return\n");
  if (result != KERN_SUCCESS)
    return 0;
  return enabled == expected_set;
}

static int finish(void) {
  DIAG("diag: finish enter; flushing prior stdio\n");
  /* NeXT crt0 calls _exit after main, so explicitly drain stdio here. */
  if (fflush(stdout) != 0)
    return 1;
  DIAG("diag: finish first fflush returned\n");
  if (failures == 0) {
    DIAG("diag: final PASS printf enter\n");
    printf("LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-PASS checks=%d failures=0 exit=0\n",
           checks);
  } else {
    DIAG("diag: final FAIL printf enter\n");
    printf("LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-FAIL checks=%d failures=%d exit=1\n",
           checks, failures);
  }
  DIAG("diag: final printf returned; flushing marker\n");
  if (fflush(stdout) != 0)
    return 1;
  DIAG("diag: finish return\n");
  return failures == 0 ? 0 : 1;
}

int main(void) {
  task_t task;
  port_name_t port;
  port_type_t set_type;
  kern_return_t result;
  int in_set;

  DIAG("diag: main entered\n");
  DIAG("diag: task_self call enter\n");
  task = task_self();
  DIAG("diag: task_self call return\n");
  CHECK("startup allocated the executable-owned compatibility set",
        PORT_ENABLED != PORT_NULL);
  if (PORT_ENABLED == PORT_NULL)
    return finish();

  set_type = PORT_TYPE_NONE;
  DIAG("diag: initial port_type call enter\n");
  result = port_type(task, PORT_ENABLED, &set_type);
  DIAG("diag: initial port_type call return\n");
  CHECK("PORT_ENABLED names a real Mach port set",
        result == KERN_SUCCESS && set_type == PORT_TYPE_SET);

  DIAG("diag: null port_enable call enter\n");
  result = port_enable(task, PORT_NULL);
  DIAG("diag: null port_enable call return\n");
  CHECK("port_enable(PORT_NULL) succeeds", result == KERN_SUCCESS);
  DIAG("diag: null port_disable call enter\n");
  result = port_disable(task, PORT_NULL);
  DIAG("diag: null port_disable call return\n");
  CHECK("port_disable(PORT_NULL) succeeds", result == KERN_SUCCESS);

  port = PORT_NULL;
  DIAG("diag: port_allocate call enter\n");
  result = port_allocate(task, &port);
  DIAG("diag: port_allocate call return\n");
  CHECK("port_allocate creates a receive right",
        result == KERN_SUCCESS && port != PORT_NULL);
  if (result != KERN_SUCCESS || port == PORT_NULL)
    return finish();

  DIAG("diag: initial membership query enter\n");
  in_set = port_is_in_set(task, port, PORT_NULL);
  DIAG("diag: initial membership query return\n");
  CHECK("newly allocated port starts outside PORT_ENABLED", in_set);
  DIAG("diag: allocated port_disable call enter\n");
  result = port_disable(task, port);
  DIAG("diag: allocated port_disable call return\n");
  CHECK("port_disable maps KERN_NOT_IN_SET to KERN_SUCCESS",
        result == KERN_SUCCESS);

  DIAG("diag: allocated port_enable call enter\n");
  result = port_enable(task, port);
  DIAG("diag: allocated port_enable call return\n");
  in_set = 0;
  if (result == KERN_SUCCESS) {
    DIAG("diag: enabled membership query enter\n");
    in_set = port_is_in_set(task, port, PORT_ENABLED);
    DIAG("diag: enabled membership query return\n");
  }
  CHECK("port_enable adds the port to PORT_ENABLED",
        result == KERN_SUCCESS && in_set);

  DIAG("diag: remove port_disable call enter\n");
  result = port_disable(task, port);
  DIAG("diag: remove port_disable call return\n");
  in_set = 0;
  if (result == KERN_SUCCESS) {
    DIAG("diag: removed membership query enter\n");
    in_set = port_is_in_set(task, port, PORT_NULL);
    DIAG("diag: removed membership query return\n");
  }
  CHECK("port_disable removes the port from PORT_ENABLED",
        result == KERN_SUCCESS && in_set);

  DIAG("diag: repeated port_disable call enter\n");
  result = port_disable(task, port);
  DIAG("diag: repeated port_disable call return\n");
  CHECK("repeated port_disable maps KERN_NOT_IN_SET to KERN_SUCCESS",
        result == KERN_SUCCESS);

  DIAG("diag: port_deallocate call enter\n");
  result = port_deallocate(task, port);
  DIAG("diag: port_deallocate call return\n");
  CHECK("port_deallocate releases the test port", result == KERN_SUCCESS);
  return finish();
}
