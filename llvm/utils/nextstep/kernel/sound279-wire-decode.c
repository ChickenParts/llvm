#include "sound279-wire-decode.h"

static unsigned int word(const unsigned char *p)
{
  return ((unsigned int)p[0] << 24) | ((unsigned int)p[1] << 16) |
         ((unsigned int)p[2] << 8) | p[3];
}

int snd279_wire_init(struct snd279_wire_view *v, const unsigned char *p,
                     unsigned int n)
{
  unsigned int kind, cursor, owner = 0;
  if (!v) return SND279_WIRE_INVALID;
  v->bytes = 0;
  v->size = v->cursor = v->kind = v->tag = v->owner = 0;
  if (!p || n < 24 || word(p + 4) != n)
    return SND279_WIRE_INVALID;
  if (word(p + 20) == 1 && n == 24) {
    kind = SND279_WIRE_NSAMPLES;
    cursor = 24;
  } else {
    if (word(p + 20) != 0 || n < 32 || word(p + 24) != 0x02200018U)
      return SND279_WIRE_UNSUPPORTED;
    cursor = 32;
    kind = SND279_WIRE_LEGACY;
    if (n > 32) {
      if (n < 36) return SND279_WIRE_INVALID;
      if (word(p + 32) == 0x06200018U) {
        if (n < 40) return SND279_WIRE_INVALID;
        if (word(p) != 0) return SND279_WIRE_UNSUPPORTED;
        kind = SND279_WIRE_SDK31;
        owner = word(p + 36);
        cursor = 40;
      } else if (word(p + 32) != 0x02200018U) {
        return SND279_WIRE_UNSUPPORTED;
      }
    }
  }
  v->bytes = p;
  v->size = n;
  v->cursor = cursor;
  v->kind = kind;
  v->tag = kind == SND279_WIRE_NSAMPLES ? 0 : word(p + 28);
  v->owner = owner;
  return SND279_WIRE_OK;
}

int snd279_wire_next(struct snd279_wire_view *v, struct snd279_component *c)
{
  const unsigned char *p;
  unsigned int remaining, type, size;
  if (!v || !c || !v->bytes || v->cursor > v->size)
    return SND279_WIRE_INVALID;
  remaining = v->size - v->cursor;
  if (!remaining) return SND279_WIRE_DONE;
  if (remaining < 8) return SND279_WIRE_INVALID;
  p = v->bytes + v->cursor;
  if (word(p) != 0x02200018U) return SND279_WIRE_UNSUPPORTED;
  type = word(p + 4);
  switch (type) {
  case 0: size = 40; break;
  case 2: size = 24; break;
  case 3: case 4: size = 16; break;
  default: return SND279_WIRE_UNSUPPORTED;
  }
  if (remaining < size) return SND279_WIRE_INVALID;
  if (type == 0) {
    if (word(v->bytes) != 0) return SND279_WIRE_UNSUPPORTED;
    if (word(p + 8) != 0x02200018U || word(p + 16) != 0x06200018U ||
        (word(p + 24) != 4 && word(p + 24) != 6) ||
        word(p + 28) != 0x00090008U)
      return SND279_WIRE_UNSUPPORTED;
  } else if (word(p + 8) != (type == 2 ? 0x02200038U : 0x02200018U)) {
    return SND279_WIRE_UNSUPPORTED;
  }
  c->type = type;
  c->offset = v->cursor;
  c->size = size;
  v->cursor += size;
  return SND279_WIRE_OK;
}
