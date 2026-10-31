/* Diagnostic public-API sound stream boundary fixture. */
#include <sound/accesssound.h>
#include <sound/filesound.h>
#include <sound/sounddriver.h>
#include <sound/sounderror.h>
#include <sound/soundstruct.h>
#include <unistd.h>

#define MARK(text)                                                           \
  do {                                                                       \
    (void)write(1, (text), sizeof(text) - 1);                                \
    (void)syscall(36);                                                       \
  } while (0)

static int fail(const char *marker, unsigned int length, int status)
{
  (void)write(1, marker, length);
  (void)syscall(36);
  return status;
}

static void mark_status(const char *prefix, unsigned int length,
                        unsigned int value)
{
  static const char hex[] = "0123456789ABCDEF";
  char digits[9];
  int index;

  for (index = 7; index >= 0; --index) {
    digits[index] = hex[value & 15];
    value >>= 4;
  }
  digits[8] = '\n';
  (void)write(1, prefix, length);
  (void)write(1, digits, sizeof(digits));
  (void)syscall(36);
}

#define STATUS(text, value) mark_status((text), sizeof(text) - 1, (value))

#define FAIL(text, status) fail((text), sizeof(text) - 1, (status))

int main(int argc, char **argv)
{
  SNDSoundStruct *sound = 0;
  port_t device = PORT_NULL;
  port_t owner = PORT_NULL;
  port_t stream = PORT_NULL;
  int protocol = 0;
  int error;

  if (argc != 2)
    return FAIL("SOUND265_LOW_ARGS_FAIL\n", 2);
  error = SNDReadSoundfile(argv[1], &sound);
  if (error != SND_ERR_NONE || sound == 0)
    return FAIL("SOUND265_LOW_READ_FAIL\n", 3);
  MARK("SOUND265_LOW_READ_OK\n");

  error = SNDAcquire(SND_ACCESS_OUT, 2, 1, -1, 0, 0, &device, &owner);
  STATUS("SOUND265_LOW_ACQUIRE_STATUS=", error);
  if (error != SND_ERR_NONE)
    return FAIL("SOUND265_LOW_ACQUIRE_FAIL\n", 4);
  MARK("SOUND265_LOW_ACQUIRE_OK\n");

  MARK("SOUND265_LOW_SETUP_BEGIN\n");
  error = snddriver_stream_setup(device, owner,
                                 SNDDRIVER_STREAM_TO_SNDOUT_44,
                                 vm_page_size / 2, 2,
                                 256 * 1024, 512 * 1024,
                                 &protocol, &stream);
  STATUS("SOUND265_LOW_SETUP_STATUS=", error);
  if (error != KERN_SUCCESS)
    return FAIL("SOUND265_LOW_SETUP_FAIL\n", 5);
  MARK("SOUND265_LOW_SETUP_OK\n");

  error = snddriver_stream_start_writing(
      stream, (char *)sound + sound->dataLocation, sound->dataSize / 2,
      0x265, 0, 0, 0, 0, 0, 0, 0, 0, PORT_NULL);
  STATUS("SOUND265_LOW_WRITE_STATUS=", error);
  if (error != KERN_SUCCESS)
    return FAIL("SOUND265_LOW_WRITE_FAIL\n", 6);
  MARK("SOUND265_LOW_WRITE_OK\n");

  error = SNDRelease(SND_ACCESS_OUT, device, owner);
  STATUS("SOUND265_LOW_RELEASE_STATUS=", error);
  if (error != SND_ERR_NONE)
    return FAIL("SOUND265_LOW_RELEASE_FAIL\n", 7);
  MARK("SOUND265_LOW_PASS\n");
  return 0;
}
