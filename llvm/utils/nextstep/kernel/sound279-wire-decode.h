/* Unlinked, bounded decoder for observed 32-bit big-endian sound messages.
 * It neither authorizes owners nor releases received rights or mappings. */
#ifndef LLVM_NEXTSTEP_SOUND279_WIRE_DECODE_H
#define LLVM_NEXTSTEP_SOUND279_WIRE_DECODE_H
#define SND279_WIRE_INVALID (-1)
#define SND279_WIRE_UNSUPPORTED (-2)
#define SND279_WIRE_OK 0
#define SND279_WIRE_DONE 1
#define SND279_WIRE_LEGACY 1
#define SND279_WIRE_SDK31 2
#define SND279_WIRE_NSAMPLES 3
struct snd279_wire_view {
  const unsigned char *bytes;
  unsigned int size, cursor, kind, tag, owner;
};
struct snd279_component {
  unsigned int type, offset, size;
};
int snd279_wire_init(struct snd279_wire_view *, const unsigned char *, unsigned int);
int snd279_wire_next(struct snd279_wire_view *, struct snd279_component *);
#endif
