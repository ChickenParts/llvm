/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Bounded parse/format checks for the original Xerox NS address helpers. */
#include <sys/types.h>
#include <netns/ns.h>
#include <stdio.h>
#include <string.h>

extern struct ns_addr ns_addr(char *);
extern char *ns_ntoa(struct ns_addr);

static struct ns_addr (*volatile ns_addr_call)(char *) = ns_addr;
static char *(*volatile ns_ntoa_call)(struct ns_addr) = ns_ntoa;
static int checks;
static int failures;

static void check(int condition, int code)
{
	++checks;
	if (!condition) {
		++failures;
		printf("LLVM-NEXTSTEP-LIBC-NS-SMOKE-FAIL %d\n", code);
	}
}

static void check_address_bytes(struct ns_addr address, int code)
{
	static const unsigned char expected_net[4] = { 0, 0, 0x08, 0xe0 };
	static const unsigned char expected_host[6] = { 0, 0, 0xaa, 0, 0x12, 0x34 };
	check(memcmp(address.x_net.c_net, expected_net, sizeof(expected_net)) == 0,
	      code);
	check(memcmp(address.x_host.c_host, expected_host, sizeof(expected_host)) == 0,
	      code + 1);
	check(address.x_port == 0x03ff, code + 2);
}

static void check_text(struct ns_addr address, const char *expected, int code)
{
	char *formatted = ns_ntoa_call(address);
	check(formatted != NULL && strcmp(formatted, expected) == 0, code);
}

int main(void)
{
	struct ns_addr dotted;
	struct ns_addr colon;
	struct ns_addr no_socket;
	struct ns_addr zero;

	dotted = ns_addr_call("2-272.AA001234H.01777");
	check_address_bytes(dotted, 1);
	check_text(dotted, "8E0.AA001234.3FF", 4);

	colon = ns_addr_call("2-272#0:0:AA:0:12:34#01777");
	check(memcmp(colon.x_net.c_net, dotted.x_net.c_net, 4) == 0, 5);
	check(memcmp(colon.x_host.c_host, dotted.x_host.c_host, 6) == 0, 6);
	check(colon.x_port == dotted.x_port, 7);
	check_text(colon, "8E0.AA001234.3FF", 8);

	no_socket = ns_addr_call("2-272.AA001234H");
	check(memcmp(no_socket.x_net.c_net, dotted.x_net.c_net, 4) == 0, 9);
	check(memcmp(no_socket.x_host.c_host, dotted.x_host.c_host, 6) == 0, 10);
	check(no_socket.x_port == 0, 11);
	check_text(no_socket, "8E0.AA001234", 12);

	zero = ns_addr_call("0");
	check(memcmp(zero.x_net.c_net, "\0\0\0\0", 4) == 0, 13);
	check(memcmp(zero.x_host.c_host, "\0\0\0\0\0\0", 6) == 0, 14);
	check(zero.x_port == 0, 15);
	check_text(zero, "0", 16);

	if (failures != 0)
		return 1;
	printf("LLVM-NEXTSTEP-LIBC-NS-SMOKE-PASS checks=%d\n", checks);
	return 0;
}
