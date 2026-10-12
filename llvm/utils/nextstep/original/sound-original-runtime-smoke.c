/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Bounded CPU and file-only checks for original NeXT sound-33 routines. */
#include <fcntl.h>
#include <sound/convertsound.h>
#include <sound/filesound.h>
#include <sound/sounderror.h>
#include <sound/soundstruct.h>
#include <sound/utilsound.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int checks;
static char output[384];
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
	append_text("LLVM-NEXTSTEP-ORIGINAL-LIBSYS-PROF-SOUND-SMOKE-");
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

static int read_exact(int fd, unsigned char *buffer, int length)
{
	int offset = 0;
	int count;

	while (offset < length) {
		count = read(fd, buffer + offset, length - offset);
		if (count <= 0)
			return 0;
		offset += count;
	}
	return 1;
}

int main(void)
{
	static const unsigned char expected_payload[8] = {
		0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04
	};
	static const unsigned char expected_file[36] = {
		0x2e, 0x73, 0x6e, 0x64, /* SND_MAGIC */
		0x00, 0x00, 0x00, 0x1c, /* dataLocation: 28 */
		0x00, 0x00, 0x00, 0x08, /* dataSize: 8 */
		0x00, 0x00, 0x00, 0x03, /* SND_FORMAT_LINEAR_16 */
		0x00, 0x00, 0x56, 0x22, /* samplingRate: 22050 */
		0x00, 0x00, 0x00, 0x02, /* channelCount: 2 */
		's', 'n', 'd', 0,
		0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x04
	};
	static const unsigned char mulaw_bytes[4] = { 0x00, 0x7f, 0x80, 0xff };
	static const unsigned char expected_linear_bytes[8] = {
		0x82, 0x84, 0x00, 0x00, 0x7d, 0x7c, 0x00, 0x00
	};
	unsigned char actual_file[sizeof(expected_file)];
	unsigned char *sound_data;
	unsigned char *linear_data;
	char path[] = "/tmp/llvm-nextstep-sound82.snd";
	char *data_pointer;
	int fd;
	int data_count;
	int data_width;
	int i;
	int trailing;
	SNDSoundStruct *sound;
	SNDSoundStruct *readback;
	SNDSoundStruct *mulaw;
	SNDSoundStruct requested;
	SNDSoundStruct *linear;

	sound = 0;
	readback = 0;
	mulaw = 0;
	linear = 0;
	(void)unlink(path);

	check(SNDAlloc(&sound, 8, SND_FORMAT_LINEAR_16, 22050, 2, 4) ==
	      SND_ERR_NONE, "linear-allocation");
	check(sound->magic == SND_MAGIC && sound->dataLocation == 28 &&
	      sound->dataSize == 8 && sound->dataFormat == SND_FORMAT_LINEAR_16 &&
	      sound->samplingRate == 22050 && sound->channelCount == 2,
	      "linear-header-fields");
	strcpy(sound->info, "snd");
	check(strcmp(sound->info, "snd") == 0, "linear-info-string");
	sound_data = (unsigned char *)sound + sound->dataLocation;
	for (i = 0; i < 8; ++i)
		sound_data[i] = expected_payload[i];
	check(SNDGetDataPointer(sound, &data_pointer, &data_count, &data_width) ==
	      SND_ERR_NONE, "linear-data-pointer-status");
	check(data_pointer == (char *)sound + 28 && data_count == 4 &&
	      data_width == 2, "linear-data-pointer-shape");
	check(SNDBytesToSamples(8, 2, SND_FORMAT_LINEAR_16) == 2,
	      "stereo-byte-to-frame-count");
	check(SNDSamplesToBytes(2, 2, SND_FORMAT_LINEAR_16) == 8,
	      "stereo-frame-to-byte-count");
	check(SNDBytesToSamples(5, 2, SND_FORMAT_LINEAR_16) == 1,
	      "partial-stereo-frame-truncation");
	check(SNDSampleCount(sound) == 2, "linear-frame-count");
	check(SNDGetDataPointer(0, &data_pointer, &data_count, &data_width) ==
	      SND_ERR_NOT_SOUND, "null-data-pointer-error");
	check(SNDFree(0) == SND_ERR_NOT_SOUND, "null-free-error");
	check(SNDReadSoundfile(0, &readback) == SND_ERR_BAD_FILENAME,
	      "null-read-path-error");
	check(SNDWriteSoundfile(0, sound) == SND_ERR_BAD_FILENAME,
	      "null-write-path-error");
	check(strcmp(SNDSoundError(SND_ERR_NOT_SOUND), "Not a sound") == 0,
	      "not-sound-error-text");
	check(strcmp(SNDSoundError(SND_ERR_BAD_FILENAME), "Bad file name") == 0,
	      "bad-filename-error-text");
	check(SNDConvertSound(sound, 0) == SND_ERR_BAD_CONFIGURATION,
	      "null-conversion-target-error");
	check(strcmp(SNDSoundError(SND_ERR_BAD_CONFIGURATION),
	             "Bad configuration") == 0, "bad-configuration-error-text");

	check(SNDWriteSoundfile(path, sound) == SND_ERR_NONE, "write-snd-file");
	fd = open(path, O_RDONLY);
	check(fd >= 0, "open-raw-snd-file");
	check(read_exact(fd, actual_file, sizeof(expected_file)),
	      "read-raw-snd-file");
	check(memcmp(actual_file, expected_file, sizeof(expected_file)) == 0,
	      "literal-big-endian-header-and-payload");
	trailing = 0;
	check(read(fd, &trailing, 1) == 0, "raw-snd-file-exact-length");
	check(close(fd) == 0, "close-raw-snd-file");
	check(SNDReadSoundfile(path, &readback) == SND_ERR_NONE,
	      "read-snd-file");
	check(readback->magic == SND_MAGIC && readback->dataLocation == 28 &&
	      readback->dataSize == 8 &&
	      readback->dataFormat == SND_FORMAT_LINEAR_16 &&
	      readback->samplingRate == 22050 && readback->channelCount == 2,
	      "readback-header-fields");
	check(strcmp(readback->info, "snd") == 0, "readback-info-string");
	check(SNDGetDataPointer(readback, &data_pointer, &data_count, &data_width) ==
	      SND_ERR_NONE, "readback-data-pointer-status");
	check(data_pointer == (char *)readback + 28 && data_count == 4 &&
	      data_width == 2, "readback-data-pointer-shape");
	check(SNDSampleCount(readback) == 2, "readback-frame-count");
	check(memcmp(data_pointer, expected_payload, sizeof(expected_payload)) == 0,
	      "readback-literal-payload");
	check(SNDFree(readback) == SND_ERR_NONE, "free-readback");
	check(SNDFree(sound) == SND_ERR_NONE, "free-linear-sound");

	check(SNDAlloc(&mulaw, 4, SND_FORMAT_MULAW_8, 22050, 1, 4) ==
	      SND_ERR_NONE, "mulaw-allocation");
	sound_data = (unsigned char *)mulaw + mulaw->dataLocation;
	for (i = 0; i < 4; ++i)
		sound_data[i] = mulaw_bytes[i];
	check(SNDiMulaw(0x00) == -32124, "mulaw-negative-peak");
	check(SNDiMulaw(0x7f) == 0, "mulaw-negative-zero");
	check(SNDiMulaw(0x80) == 32124, "mulaw-positive-peak");
	check(SNDiMulaw(0xff) == 0, "mulaw-positive-zero");
	requested.magic = SND_MAGIC;
	requested.dataLocation = 0;
	requested.dataSize = 0;
	requested.dataFormat = SND_FORMAT_LINEAR_16;
	requested.samplingRate = 22050;
	requested.channelCount = 1;
	requested.info[0] = '\0';
	linear = &requested;
	check(SNDConvertSound(mulaw, &linear) == SND_ERR_NONE,
	      "mulaw-to-linear-conversion");
	check(linear->magic == SND_MAGIC && linear->dataLocation == 28 &&
	      linear->dataSize == 8 &&
	      linear->dataFormat == SND_FORMAT_LINEAR_16 &&
	      linear->samplingRate == 22050 && linear->channelCount == 1,
	      "converted-header-fields");
	check(SNDGetDataPointer(linear, &data_pointer, &data_count, &data_width) ==
	      SND_ERR_NONE, "converted-data-pointer-status");
	check(data_count == 4 && data_width == 2, "converted-data-pointer-shape");
	check(SNDSampleCount(linear) == 4, "converted-sample-count");
	linear_data = (unsigned char *)linear + linear->dataLocation;
	check(memcmp(linear_data, expected_linear_bytes,
	             sizeof(expected_linear_bytes)) == 0,
	      "literal-mulaw-conversion-bytes");
	check(SNDFree(linear) == SND_ERR_NONE, "free-linear-conversion");
	check(SNDFree(mulaw) == SND_ERR_NONE, "free-mulaw-sound");
	check(unlink(path) == 0, "remove-snd-file");

	report_and_exit(0, 0);
	return 0;
}
