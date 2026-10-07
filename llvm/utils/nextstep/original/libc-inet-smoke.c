/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Bounded parse/format and classful host-part checks for original libc/inet. */
#include <arpa/inet.h>
#include <netinet/in.h>
#include <stdio.h>
#include <string.h>

/* These two declarations are present in the original public libc.h. */
extern int inet_netof(struct in_addr);
extern int inet_lnaof(struct in_addr);

static unsigned long (*volatile inet_addr_call)(char *) = inet_addr;
static unsigned long (*volatile inet_network_call)(char *) = inet_network;
static int (*volatile inet_netof_call)(struct in_addr) = inet_netof;
static char *(*volatile inet_ntoa_call)(struct in_addr) = inet_ntoa;
static int (*volatile inet_lnaof_call)(struct in_addr) = inet_lnaof;
static struct in_addr (*volatile inet_makeaddr_call)(int, int) = inet_makeaddr;

static int checks;
static int failures;

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBC-INET-SMOKE-FAIL %d\n", code);
	}
}

static void check_address(struct in_addr address, const char *expected, int code)
{
	char *formatted = inet_ntoa_call(address);
	check(formatted != NULL && strcmp(formatted, expected) == 0, code);
}

int main(void)
{
	struct in_addr address;
	struct in_addr made;

	address.s_addr = inet_addr_call("0xc0.0250.1.12");
	check(address.s_addr != (unsigned long)-1, 1);
	check_address(address, "192.168.1.12", 2);

	address.s_addr = inet_addr_call("10.1");
	check(address.s_addr != (unsigned long)-1, 3);
	check_address(address, "10.0.0.1", 4);

	address.s_addr = inet_addr_call("172.16.258");
	check(address.s_addr != (unsigned long)-1, 5);
	check_address(address, "172.16.1.2", 6);

	check(inet_network_call("0xc0.0250.1.12") == 0xc0a8010cUL, 7);
	check(inet_network_call("1.2.3.4.5") == (unsigned long)-1, 8);
	check(inet_addr_call("1.2.3.4.5") == (unsigned long)-1, 9);

	address.s_addr = inet_addr_call("10.18.52.86");
	check(inet_netof_call(address) == 10, 10);
	check(inet_lnaof_call(address) == 0x123456, 11);

	address.s_addr = inet_addr_call("172.16.18.52");
	check(inet_netof_call(address) == 0xac10, 12);
	check(inet_lnaof_call(address) == 0x1234, 13);

	address.s_addr = inet_addr_call("192.168.1.9");
	check(inet_netof_call(address) == 0xc0a801, 14);
	check(inet_lnaof_call(address) == 9, 15);

	made = inet_makeaddr_call(10, 0x123456);
	check_address(made, "10.18.52.86", 16);
	made = inet_makeaddr_call(0xac10, 0x1234);
	check_address(made, "172.16.18.52", 17);
	made = inet_makeaddr_call(0xc0a801, 9);
	check_address(made, "192.168.1.9", 18);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBC-INET-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
