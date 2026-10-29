/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <mach/mach.h>
#include <servers/netname.h>
#include <stdio.h>
extern port_t name_server_port;
int main(void) {
  port_t result = PORT_NULL;
  kern_return_t status;
  status = netname_look_up(name_server_port, "", "NextStep(tm) Window Server", &result);
  printf("LOOKUP status=%d port=%d nameserver=%d\n", status, result, name_server_port);
  if (status != NETNAME_SUCCESS || result == PORT_NULL) return 1;
  puts("NEXT_WINDOWSERVER_NAME_LOOKUP_PASS");
  return 0;
}
