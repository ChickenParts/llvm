/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach.h>
#include <stdio.h>

/* Supplied by the pinned libc-34.1 compatibility archive. */
extern port_set_name_t PORT_ENABLED;
kern_return_t port_enable(task_t task, port_name_t port_name);
kern_return_t port_disable(task_t task, port_name_t port_name);

static int checks;
static int failures;

#define CHECK(label, condition)                                                \
  do {                                                                         \
    ++checks;                                                                  \
    if (condition)                                                             \
      printf("PASS %s\n", label);                                             \
    else {                                                                     \
      ++failures;                                                              \
      printf("FAIL %s\n", label);                                             \
    }                                                                          \
  } while (0)

static int port_is_in_set(task_t task, port_name_t port,
                          port_set_name_t expected_set) {
  port_set_name_t enabled;
  int message_count;
  int backlog;
  boolean_t ownership;
  boolean_t receive_rights;

  enabled = PORT_NULL;
  message_count = 0;
  backlog = 0;
  ownership = 0;
  receive_rights = 0;
  if (port_status(task, port, &enabled, &message_count, &backlog, &ownership,
                  &receive_rights) != KERN_SUCCESS)
    return 0;
  return enabled == expected_set;
}

static int finish(void) {
  /* NeXT crt0 calls _exit after main, so explicitly drain stdio here. */
  if (fflush(stdout) != 0)
    return 1;
  if (failures == 0)
    printf("LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-PASS checks=%d failures=0 exit=0\n",
           checks);
  else
    printf("LLVM-NEXTSTEP-LEGACY-MACH-COMPAT-FAIL checks=%d failures=%d exit=1\n",
           checks, failures);
  if (fflush(stdout) != 0)
    return 1;
  return failures == 0 ? 0 : 1;
}

int main(void) {
  task_t task;
  port_name_t port;
  port_type_t set_type;
  kern_return_t result;

  task = task_self();
  CHECK("startup allocated the executable-owned compatibility set",
        PORT_ENABLED != PORT_NULL);
  if (PORT_ENABLED == PORT_NULL)
    return finish();

  set_type = PORT_TYPE_NONE;
  result = port_type(task, PORT_ENABLED, &set_type);
  CHECK("PORT_ENABLED names a real Mach port set",
        result == KERN_SUCCESS && set_type == PORT_TYPE_SET);

  CHECK("port_enable(PORT_NULL) succeeds",
        port_enable(task, PORT_NULL) == KERN_SUCCESS);
  CHECK("port_disable(PORT_NULL) succeeds",
        port_disable(task, PORT_NULL) == KERN_SUCCESS);

  port = PORT_NULL;
  result = port_allocate(task, &port);
  CHECK("port_allocate creates a receive right",
        result == KERN_SUCCESS && port != PORT_NULL);
  if (result != KERN_SUCCESS || port == PORT_NULL)
    return finish();

  CHECK("newly allocated port starts outside PORT_ENABLED",
        port_is_in_set(task, port, PORT_NULL));
  CHECK("port_disable maps KERN_NOT_IN_SET to KERN_SUCCESS",
        port_disable(task, port) == KERN_SUCCESS);
  CHECK("port_enable adds the port to PORT_ENABLED",
        port_enable(task, port) == KERN_SUCCESS &&
            port_is_in_set(task, port, PORT_ENABLED));
  CHECK("port_disable removes the port from PORT_ENABLED",
        port_disable(task, port) == KERN_SUCCESS &&
            port_is_in_set(task, port, PORT_NULL));
  CHECK("repeated port_disable maps KERN_NOT_IN_SET to KERN_SUCCESS",
        port_disable(task, port) == KERN_SUCCESS);

  result = port_deallocate(task, port);
  CHECK("port_deallocate releases the test port", result == KERN_SUCCESS);
  return finish();
}
