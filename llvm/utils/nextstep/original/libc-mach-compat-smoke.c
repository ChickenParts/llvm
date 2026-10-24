// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Acceptance fixture only: startup must initialize the original port set.
#include <mach.h>
extern port_set_name_t PORT_ENABLED;
extern kern_return_t port_enable(task_t, port_name_t);
extern kern_return_t port_disable(task_t, port_name_t);

static int check_members(task_t task, port_name_t port, unsigned int expected) {
  port_name_array_t members = 0;
  unsigned int count = 0;
  kern_return_t kr = port_set_status(task, PORT_ENABLED, &members, &count);
  int bad = kr != KERN_SUCCESS || count != expected;
  if (!bad && expected && members[0] != port) bad = 1;
  if (members && count)
    if (vm_deallocate(task, (vm_address_t)members,
                      count * sizeof(*members)) != KERN_SUCCESS) bad = 1;
  return bad;
}
int main(void) {
  task_t task;
  port_name_t port;
  if (!vm_page_size) return 12;
  task = task_self();
  port = PORT_NULL;
  if (!task || !PORT_ENABLED) return 1;
  if (check_members(task, 0, 0)) return 2;
  if (port_enable(task, PORT_NULL) != KERN_SUCCESS) return 3;
  if (port_disable(task, PORT_NULL) != KERN_SUCCESS) return 4;
  if (port_allocate(task, &port) != KERN_SUCCESS || !port) return 5;
  if (port_enable(task, port) != KERN_SUCCESS) return 6;
  if (check_members(task, port, 1)) return 7;
  if (port_disable(task, port) != KERN_SUCCESS) return 8;
  if (check_members(task, port, 0)) return 9;
  if (port_disable(task, port) != KERN_SUCCESS) return 10;
  if (port_deallocate(task, port) != KERN_SUCCESS) return 11;
  return 0;
}
