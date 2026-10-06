/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Exercise syscall wrappers from the archived libc/next/sys STD assembly. */
#include <errno.h>
#include <fcntl.h>

/* These declarations match libc-34.1/usr.include/libc.h. */
extern int getpid(void);
extern int open(const char *, int, ...);
extern int read(int, void *, int);
extern int write(int, const void *, int);
extern int close(int);

static int (*volatile syscall_getpid)(void) = getpid;
static int (*volatile syscall_open)(const char *, int, ...) = open;
static int (*volatile syscall_read)(int, void *, int) = read;
static int (*volatile syscall_write)(int, const void *, int) = write;
static int (*volatile syscall_close)(int) = close;

static const char roundtrip_path[] = "/tmp/nextstep-original-syscall-smoke";
static const char payload[] = "original syscall assembly roundtrip\n";
static char actual[sizeof(payload)];
static char failure[] = "LLVM-NEXTSTEP-LIBC-NEXT-SYS-SMOKE-FAIL check=00\n";
static char passed[] = "LLVM-NEXTSTEP-LIBC-NEXT-SYS-SMOKE-PASS checks=11\n";

static int fail(int check)
{
	failure[sizeof(failure) - 4] = '0' + check / 10;
	failure[sizeof(failure) - 3] = '0' + check % 10;
	syscall_write(1, failure, sizeof(failure) - 1);
	return check;
}

int main(void)
{
	int descriptor;
	int count;
	int index;

	if (syscall_getpid() <= 0)
		return fail(1);

	descriptor = syscall_open(roundtrip_path,
				  O_CREAT | O_TRUNC | O_RDWR, 0600);
	if (descriptor < 0)
		return fail(2);
	if (syscall_write(descriptor, payload, sizeof(payload) - 1) !=
	    sizeof(payload) - 1)
		return fail(3);
	if (syscall_close(descriptor) != 0)
		return fail(4);

	descriptor = syscall_open(roundtrip_path, O_RDONLY, 0);
	if (descriptor < 0)
		return fail(5);
	count = syscall_read(descriptor, actual, sizeof(actual) - 1);
	if (count != sizeof(payload) - 1)
		return fail(6);
	for (index = 0; index < sizeof(payload) - 1; ++index) {
		if (actual[index] != payload[index])
			return fail(7);
	}
	if (syscall_close(descriptor) != 0)
		return fail(8);

	errno = 0;
	if (syscall_open("/", O_CREAT | O_EXCL | O_WRONLY, 0600) != -1)
		return fail(9);
	if (errno == 0)
		return fail(10);

	if (syscall_write(1, passed, sizeof(passed) - 1) != sizeof(passed) - 1)
		return fail(11);
	return 0;
}
