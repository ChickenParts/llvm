#include "sound279-lifecycle.h"
static struct snd279_name *find(struct snd279_lifecycle *l, unsigned int name)
{
  struct snd279_name *n;
  for (n = l->names; n; n = n->next) if (n->name == name) return n;
  return 0;
}
void snd279_lifecycle_init(struct snd279_lifecycle *l)
{
  l->names = 0; l->activities = 0; l->pins = 0; l->purging = 0; l->releasing = 0;
}
void snd279_name_init(struct snd279_name *n)
{
  n->next = 0; n->registry = 0; n->name = n->refs = n->releasing = 0;
}
int snd279_name_register(struct snd279_lifecycle *l, struct snd279_name *n,
                         unsigned int name)
{
  if (!l || !n || n->registry || !name || l->releasing || l->purging || find(l, name)) return -1;
  n->registry = l; n->name = name; n->next = l->names; l->names = n;
  return 0;
}
int snd279_name_acquire(struct snd279_lifecycle *l, unsigned int name)
{
  struct snd279_name *n = l ? find(l, name) : 0;
  if (!n || l->releasing || l->purging || n->releasing || n->refs == ~0U) return -1;
  ++n->refs; return 0;
}
int snd279_name_drop(struct snd279_lifecycle *l, unsigned int name)
{
  struct snd279_name *n = l ? find(l, name) : 0;
  if (!n || n->releasing || !n->refs) return -1;
  --n->refs; return 0;
}
int snd279_name_release_begin(struct snd279_lifecycle *l, unsigned int name)
{
  struct snd279_name *n = l ? find(l, name) : 0;
  if (!n || n->releasing || n->refs || l->activities || l->purging || l->releasing) return -1;
  n->releasing = 1; l->releasing = 1; return 0;
}
int snd279_name_release_done(struct snd279_lifecycle *l, unsigned int name)
{
  struct snd279_name **p, *n;
  if (!l) return -1;
  for (p = &l->names; *p && (*p)->name != name; p = &(*p)->next) {}
  n = *p;
  if (!n || !n->releasing || n->refs) return -1;
  *p = n->next; l->releasing = 0; snd279_name_init(n); return 0;
}
int snd279_activity_enter(struct snd279_lifecycle *l)
{
  if (!l || l->purging || l->releasing || l->activities == ~0U) return -1;
  ++l->activities; return 0;
}
int snd279_activity_leave(struct snd279_lifecycle *l)
{
  if (!l || l->purging || !l->activities) return -1;
  --l->activities; return 0;
}
int snd279_pin_enter(struct snd279_lifecycle *l)
{
  if (!l || l->purging || l->pins == ~0U) return -1;
  ++l->pins; return 0;
}
int snd279_pin_leave(struct snd279_lifecycle *l)
{
  if (!l || !l->pins) return -1;
  --l->pins; return 0;
}
int snd279_purge_begin(struct snd279_lifecycle *l)
{
  if (!l || l->purging || l->releasing || l->activities || l->pins) return -1;
  l->purging = 1; return 0;
}
int snd279_purge_done(struct snd279_lifecycle *l)
{
  if (!l || !l->purging || l->activities) return -1;
  l->purging = 0; return 0;
}
