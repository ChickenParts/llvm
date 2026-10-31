/* Diagnostic source-built sound-33 guest fixture. */
#include <sound/performsound.h>
#include <sound/sounderror.h>
#include <sound/soundstruct.h>
#include <sound/filesound.h>
#include <sound/utilsound.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>

static void status(const char *name, unsigned int value) { static const char h[] = "0123456789ABCDEF"; char b[9]; int i; for(i=7;i>=0;--i){b[i]=h[value&15]; value>>=4;} b[8]=10; (void)write(1,name,strlen(name)); (void)write(1,b,9); (void)syscall(36); }

static volatile int begin_count;
static volatile int end_count;
static volatile int begin_error = -1;
static volatile int end_error = -1;
static volatile int begin_tag;
static volatile int end_tag;

#define MARK(text)                                                           \
  do {                                                                       \
    (void)write(1, (text), sizeof(text) - 1);                                \
    (void)syscall(36);                                                       \
  } while (0)

static int begin_callback(SNDSoundStruct *sound, int tag, int error)
{
  (void)sound;
  begin_count++;
  begin_tag = tag;
  begin_error = error;
  MARK("SOUND265_BEGIN\n");
  return 0;
}

static int end_callback(SNDSoundStruct *sound, int tag, int error)
{
  (void)sound;
  end_count++;
  end_tag = tag;
  end_error = error;
  MARK("SOUND265_END\n");
  return 0;
}

static void fail(int status)
{
  static const char prefix[] = "SOUND265_NATIVE_FAIL\n";
  (void)write(1, prefix, sizeof(prefix) - 1);
  (void)syscall(36);
  exit(status);
}

int main(int argc, char **argv)
{
  static const char pass[] = "SOUND265_NATIVE_PASS\n";
  static const char missing[] = "/private/tmp/sound265-missing.snd";
  SNDSoundStruct *sound = 0;
  const int tag = 0x265;
  int error;

  if (argc != 2)
    fail(2);
  if (SNDPlaySoundfile((char *)missing, 2) != SND_ERR_CANNOT_OPEN)
    fail(3);
  MARK("SOUND265_MISSING_OK\n");
  error = SNDReadSoundfile(argv[1], &sound);
  if (error != SND_ERR_NONE || sound == 0 || sound->magic != SND_MAGIC)
    fail(4);
  MARK("SOUND265_READ_OK\n");
  MARK("SOUND265_START_BEGIN\n");
  error = SNDStartPlaying(sound, tag, 2, 1, begin_callback, end_callback);
  status("SOUND265_START_STATUS=", error);
  if (error != SND_ERR_NONE)
    fail(5);
  MARK("SOUND265_START_OK\n");
  if (SNDWait(tag) != SND_ERR_NONE)
    fail(6);
  MARK("SOUND265_WAIT_OK\n");
  if (begin_count != 1 || end_count != 1 || begin_error != SND_ERR_NONE ||
      end_error != SND_ERR_NONE || begin_tag != tag || end_tag != tag)
    fail(7);
  if (SNDWait(0) != SND_ERR_NONE)
    fail(8);
  if (SNDFree(sound) != SND_ERR_NONE)
    fail(9);
  (void)write(1, pass, sizeof(pass) - 1);
  (void)syscall(36);
  return 0;
}
