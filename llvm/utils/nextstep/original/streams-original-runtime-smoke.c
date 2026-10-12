/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/*
 * Bounded guest checks for original NeXT memory streams.  The cases follow
 * the NeXTSTEP 3.1 streams.h contract and streams-21 memory_funcs.c:
 * read-only caller buffers, NXUngetc's one-character rewind, EOF, seek/tell,
 * dynamic write buffers, and close-time buffer ownership.
 */
#include <stdio.h>
#include <stdlib.h>
#include <streams/streams.h>
#include <unistd.h>

static int checks;
static char output[192];
static int output_length;

static void append_text(const char *text)
{
	while (*text)
		output[output_length++] = *text++;
}

static void append_unsigned(unsigned int value)
{
	char digits[10];
	int count = 0;

	if (value == 0) {
		digits[count++] = '0';
	} else {
		while (value != 0) {
			digits[count++] = (char)('0' + (value % 10));
			value /= 10;
		}
	}
	while (count > 0)
		output[output_length++] = digits[--count];
}

static void report_and_exit(int status, const char *failure)
{
	output_length = 0;
	append_text("LLVM-NEXTSTEP-ORIGINAL-LIBSYS-PROF-STREAMS-SMOKE-");
	append_text(status == 0 ? "PASS checks=" : "FAIL checks=");
	append_unsigned((unsigned int)checks);
	append_text(status == 0 ? " failures=0 exit=0\n" : " failures=1 exit=");
	if (status != 0) {
		append_unsigned((unsigned int)status);
		append_text(" failure=");
		append_text(failure);
		output[output_length++] = '\n';
	}
	(void)write(1, output, output_length);
	exit(status);
}

static void check(int condition, const char *failure)
{
	++checks;
	if (!condition)
		report_and_exit(1, failure);
}

int main(void)
{
	static const char read_seed[] = { 'N', '\0', 'X', '!' };
	static const char initial_write[] = { 'A', 'B', 'C', 'D' };
	static const char replacement[] = { 'X' };
	static const char expected_write[] = { 'A', 'X', '!', 'D' };
	char first[2];
	char rest[2];
	char *read_buffer;
	char *write_buffer;
	int read_length;
	int read_capacity;
	int write_length;
	int write_capacity;
	NXStream *reader;
	NXStream *writer;

	reader = NXOpenMemory(read_seed, sizeof(read_seed), NX_READONLY);
	check(reader != 0, "read-open");
	check(NXRead(reader, first, sizeof(first)) == sizeof(first),
	      "read-count");
	check(first[0] == 'N' && first[1] == '\0', "read-known-bytes");
	check(NXTell(reader) == 2, "read-position");
	NXSeek(reader, 0, NX_FROMSTART);
	check(NXTell(reader) == 0, "read-seek-start");
	check(NXGetc(reader) == 'N', "read-getc");
	check(NXTell(reader) == 1, "read-getc-position");
	NXUngetc(reader);
	check(NXTell(reader) == 0, "read-ungetc-position");
	check(NXGetc(reader) == 'N', "read-ungetc-byte");
	NXSeek(reader, 1, NX_FROMCURRENT);
	check(NXTell(reader) == 2, "read-seek-current");
	check(NXRead(reader, rest, sizeof(rest)) == sizeof(rest),
	      "read-rest-count");
	check(rest[0] == 'X' && rest[1] == '!', "read-rest-bytes");
	check(NXTell(reader) == 4, "read-end-position");
	check(NXGetc(reader) == EOF, "read-eof");
	check(NXAtEOS(reader) != 0, "read-eos-flag");
	check(NXTell(reader) == 4, "read-eof-position");
	NXSeek(reader, 0, NX_FROMSTART);
	check(NXAtEOS(reader) == 0 && NXTell(reader) == 0,
	      "read-seek-clears-eos");
	check(NXGetc(reader) == 'N', "read-after-eos-seek");
	NXGetMemoryBuffer(reader, &read_buffer, &read_length, &read_capacity);
	check(read_buffer == (char *)read_seed && read_length == 4 &&
	      read_capacity == 4, "read-buffer-metadata");
	NXCloseMemory(reader, NX_SAVEBUFFER);
	check(read_seed[0] == 'N' && read_seed[1] == '\0' &&
	      read_seed[2] == 'X' && read_seed[3] == '!',
	      "read-close-input-preserved");

	writer = NXOpenMemory(0, 0, NX_WRITEONLY);
	check(writer != 0, "write-open");
	check(NXWrite(writer, initial_write, sizeof(initial_write)) ==
	      sizeof(initial_write), "write-count");
	check(NXTell(writer) == 4, "write-position");
	NXSeek(writer, 1, NX_FROMSTART);
	check(NXTell(writer) == 1, "write-seek-start");
	check(NXWrite(writer, replacement, sizeof(replacement)) ==
	      sizeof(replacement), "write-replace-count");
	check(NXTell(writer) == 2, "write-replace-position");
	(void)NXPutc(writer, '!');
	check(NXTell(writer) == 3, "write-putc-position");
	NXSeek(writer, -1, NX_FROMEND);
	check(NXTell(writer) == 3, "write-seek-from-end");
	NXSeek(writer, 0, NX_FROMEND);
	check(NXTell(writer) == 4, "write-seek-end");
	check(NXFlush(writer) == 4, "write-flush-count");
	check(NXTell(writer) == 4, "write-flush-position");
	NXGetMemoryBuffer(writer, &write_buffer, &write_length, &write_capacity);
	check(write_buffer != 0 && write_length == 4 && write_capacity >= 4,
	      "write-buffer-metadata");
	check(write_buffer[0] == expected_write[0] &&
	      write_buffer[1] == expected_write[1] &&
	      write_buffer[2] == expected_write[2] &&
	      write_buffer[3] == expected_write[3], "write-known-bytes");
	/* Save the internally allocated output buffer for caller access. */
	NXCloseMemory(writer, NX_SAVEBUFFER);
	check(write_buffer[0] == expected_write[0] &&
	      write_buffer[1] == expected_write[1] &&
	      write_buffer[2] == expected_write[2] &&
	      write_buffer[3] == expected_write[3], "write-close-save-buffer-content");

	report_and_exit(0, 0);
	return 0;
}
