/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Guest checks for selected original libc/stdio archive entry points. */
#include <stdio.h>
#include <stdlib.h>

#define SMOKE_BYTES (BUFSIZ + 1)

static FILE *(*volatile stdio_fopen)(const char *, const char *) = fopen;
static int (*volatile stdio_fclose)(FILE *) = fclose;
static size_t (*volatile stdio_fread)(void *, size_t, size_t, FILE *) = fread;
static size_t (*volatile stdio_fwrite)(const void *, size_t, size_t, FILE *) = fwrite;
static int (*volatile stdio_fgetc)(FILE *) = fgetc;
static int (*volatile stdio_puts)(const char *) = puts;

static unsigned char expected[SMOKE_BYTES];
static unsigned char actual[SMOKE_BYTES];
static int checks;
static char pass_message[] = "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-PASS checks=0";

static void fail(const char *message, int status)
{
	stdio_puts(message);
	exit(status);
}

static void check(int condition, const char *message, int status)
{
	++checks;
	if (!condition)
		fail(message, status);
}

int main(int argc, char **argv)
{
	FILE *stream;
	size_t index;
	size_t written;
	size_t read_count;

	check(argc == 2, "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL arguments", 2);

	for (index = 0; index < sizeof(expected); ++index)
		expected[index] = (unsigned char)((index * 37U + index / 17U) & 0xffU);

	stream = stdio_fopen(argv[1], "w");
	check(stream != NULL, "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL open-write", 3);
	written = stdio_fwrite(expected, 1, sizeof(expected), stream);
	check(written == sizeof(expected), "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL fwrite", 4);
	check(stdio_fclose(stream) == 0,
	      "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL close-write", 5);

	stream = stdio_fopen(argv[1], "r");
	check(stream != NULL, "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL open-read", 6);
	read_count = stdio_fread(actual, 1, sizeof(actual), stream);
	check(read_count == sizeof(actual),
	      "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL fread", 7);
	for (index = 0; index < sizeof(expected); ++index) {
		if (actual[index] != expected[index])
			break;
	}
	check(index == sizeof(expected),
	      "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL data", 8);
	check(stdio_fgetc(stream) == EOF,
	      "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL trailing-byte", 9);
	check(stdio_fclose(stream) == 0,
	      "LLVM-NEXTSTEP-LIBC-STDIO-SMOKE-FAIL close-read", 10);

	pass_message[sizeof(pass_message) - 2] = '0' + checks;
	stdio_puts(pass_message);
	exit(0);
	return 12;
}
