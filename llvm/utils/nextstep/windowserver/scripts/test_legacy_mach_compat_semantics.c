/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

#include <mach.h>

#include <stdlib.h>

extern port_set_name_t PORT_ENABLED;
task_t task_self_ = 19;

static int allocation_calls;
static int add_calls;
static int remove_calls;
static task_t recorded_task;
static port_set_name_t *recorded_set_address;
static port_set_name_t recorded_set;
static port_name_t recorded_port;
static kern_return_t add_result;
static kern_return_t remove_result;
static kern_return_t allocation_result;

void compat_init(void);
kern_return_t port_enable(task_t, port_name_t);
kern_return_t port_disable(task_t, port_name_t);

kern_return_t port_set_allocate(task_t task, port_set_name_t *set) {
  ++allocation_calls;
  recorded_task = task;
  recorded_set_address = set;
  if (allocation_result == KERN_SUCCESS)
    *set = 27;
  return allocation_result;
}

kern_return_t port_set_add(task_t task, port_set_name_t set, port_name_t port) {
  ++add_calls;
  recorded_task = task;
  recorded_set = set;
  recorded_port = port;
  return add_result;
}

kern_return_t port_set_remove(task_t task, port_name_t port) {
  ++remove_calls;
  recorded_task = task;
  recorded_port = port;
  return remove_result;
}

static void require(int condition) {
  if (!condition)
    abort();
}

int main(void) {
  require(sizeof(port_set_name_t) == 4);
  require(KERN_NOT_IN_SET == 12);
  require(PORT_ENABLED == PORT_NULL);
  allocation_result = KERN_SUCCESS;
  compat_init();
  require(allocation_calls == 1);
  require(recorded_task == task_self_);
  require(recorded_set_address == &PORT_ENABLED);
  require(PORT_ENABLED == 27);

  require(port_enable(4, PORT_NULL) == KERN_SUCCESS);
  require(add_calls == 0);
  add_result = 11;
  require(port_enable(5, 31) == 11);
  require(add_calls == 1 && recorded_task == 5);
  require(recorded_set == 27 && recorded_port == 31);

  require(port_disable(6, PORT_NULL) == KERN_SUCCESS);
  require(remove_calls == 0);
  remove_result = KERN_NOT_IN_SET;
  require(port_disable(7, 32) == KERN_SUCCESS);
  require(remove_calls == 1 && recorded_task == 7 && recorded_port == 32);
  remove_result = 13;
  require(port_disable(8, 33) == 13);
  require(remove_calls == 2 && recorded_task == 8 && recorded_port == 33);

  allocation_result = KERN_INVALID_ARGUMENT;
  PORT_ENABLED = 42;
  compat_init();
  require(allocation_calls == 2);
  require(recorded_set_address == &PORT_ENABLED);
  require(PORT_ENABLED == 42);
  PORT_ENABLED = PORT_NULL;
  compat_init();
  require(allocation_calls == 3);
  require(recorded_set_address == &PORT_ENABLED);
  require(PORT_ENABLED == PORT_NULL);
  return 0;
}
