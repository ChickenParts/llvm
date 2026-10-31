/* Staged owner-lifetime primitive for the optional sound compatibility work.
 *
 * These routines do not acquire locks, allocate records, manipulate Mach
 * rights, remove ports, or manage DMA. Every access to a registry and its
 * records must be serialized by the caller. A detached record may be freed
 * only after the caller has handled its associated resources. This primitive
 * is not connected to the kernel build or enabled by an option.
 */
#ifndef LLVM_NEXTSTEP_SOUND279_OWNER_STATE_H
#define LLVM_NEXTSTEP_SOUND279_OWNER_STATE_H

#define SND279_ERROR (-1)
#define SND279_PENDING 0
#define SND279_OK 0
#define SND279_DETACHED 1

struct snd279_owner {
  struct snd279_owner *next;
  unsigned int name;
  unsigned int refs;
  unsigned int state;
};

struct snd279_registry {
  struct snd279_owner *head;
};

void snd279_registry_init(struct snd279_registry *registry);
/* Only call on a new or already detached record, under the caller's lock. */
void snd279_owner_init(struct snd279_owner *owner);
int snd279_registry_empty(const struct snd279_registry *registry);
int snd279_owner_add(struct snd279_registry *registry,
                     struct snd279_owner *owner, unsigned int name);
/* Find returns a borrowed pointer; hold it before releasing the caller's lock. */
struct snd279_owner *snd279_owner_find(struct snd279_registry *registry,
                                       unsigned int name);
int snd279_owner_hold(struct snd279_registry *registry,
                      struct snd279_owner *owner);
/* Close and put return DETACHED exactly once when caller cleanup may begin,
 * PENDING when the record remains registered, or ERROR for an invalid call. */
int snd279_owner_close(struct snd279_registry *registry,
                       struct snd279_owner *owner);
int snd279_owner_put(struct snd279_registry *registry,
                     struct snd279_owner *owner);
#endif
