#include "sound279-owner-state.h"

typedef char snd279_name_requires_32_bits[(sizeof(unsigned int) == 4) ? 1 : -1];

#define SND279_OWNER_DETACHED 0U
#define SND279_OWNER_LIVE 1U
#define SND279_OWNER_DRAINING 2U
#define SND279_OWNER_CLEANUP 3U

static struct snd279_owner **snd279_owner_link(struct snd279_registry *registry,
                                               struct snd279_owner *owner)
{
  struct snd279_owner **link = &registry->head;
  while (*link && *link != owner)
    link = &(*link)->next;
  return link;
}

void snd279_registry_init(struct snd279_registry *registry)
{
  registry->head = 0;
  registry->teardown = 0;
}

void snd279_owner_init(struct snd279_owner *owner)
{
  owner->next = 0;
  owner->name = 0;
  owner->refs = 0;
  owner->state = SND279_OWNER_DETACHED;
}

int snd279_registry_empty(const struct snd279_registry *registry)
{
  return registry->head == 0 && !registry->teardown;
}

int snd279_owner_add(struct snd279_registry *registry,
                     struct snd279_owner *owner, unsigned int name)
{
  struct snd279_owner *current;
  if (!name || registry->teardown ||
      owner->state != SND279_OWNER_DETACHED || owner->refs)
    return SND279_ERROR;
  for (current = registry->head; current; current = current->next)
    if (current == owner || current->name == name ||
        current->state == SND279_OWNER_CLEANUP)
      return SND279_ERROR;
  owner->name = name;
  owner->state = SND279_OWNER_LIVE;
  owner->next = registry->head;
  registry->head = owner;
  return SND279_OK;
}

struct snd279_owner *snd279_owner_find(struct snd279_registry *registry,
                                       unsigned int name)
{
  struct snd279_owner *current;
  for (current = registry->head; current; current = current->next)
    if (current->state == SND279_OWNER_LIVE && current->name == name)
      return current;
  return 0;
}

int snd279_owner_hold(struct snd279_registry *registry,
                      struct snd279_owner *owner)
{
  if (owner->state != SND279_OWNER_LIVE || owner->refs == ~0U ||
      *snd279_owner_link(registry, owner) != owner)
    return SND279_ERROR;
  ++owner->refs;
  return SND279_OK;
}

int snd279_owner_close(struct snd279_registry *registry,
                       struct snd279_owner *owner)
{
  if (owner->state != SND279_OWNER_LIVE ||
      *snd279_owner_link(registry, owner) != owner)
    return SND279_ERROR;
  owner->state = owner->refs ? SND279_OWNER_DRAINING : SND279_OWNER_CLEANUP;
  return owner->refs ? SND279_PENDING : SND279_CLEANUP_READY;
}

int snd279_owner_put(struct snd279_registry *registry,
                     struct snd279_owner *owner)
{
  if ((owner->state != SND279_OWNER_LIVE &&
       owner->state != SND279_OWNER_DRAINING) || !owner->refs ||
      *snd279_owner_link(registry, owner) != owner)
    return SND279_ERROR;
  --owner->refs;
  if (owner->state == SND279_OWNER_DRAINING && !owner->refs) {
    owner->state = SND279_OWNER_CLEANUP;
    return SND279_CLEANUP_READY;
  }
  return SND279_PENDING;
}

int snd279_owner_cleanup_done(struct snd279_registry *registry,
                              struct snd279_owner *owner)
{
  struct snd279_owner **link = snd279_owner_link(registry, owner);
  if (*link != owner || owner->state != SND279_OWNER_CLEANUP || owner->refs)
    return SND279_ERROR;
  *link = owner->next;
  owner->next = 0;
  owner->name = 0;
  owner->state = SND279_OWNER_DETACHED;
  if (!registry->head) {
    registry->teardown = 1;
    return SND279_TEARDOWN_READY;
  }
  return SND279_DETACHED;
}

int snd279_registry_end_teardown(struct snd279_registry *registry)
{
  if (!registry->teardown || registry->head)
    return SND279_ERROR;
  registry->teardown = 0;
  return SND279_OK;
}
