/* Staged owner-lifetime primitive for the optional sound compatibility work.
 *
 * The caller serializes every registry/record access. These routines do not
 * allocate records, manipulate Mach rights, remove ports, or manage DMA. A
 * global lifecycle lock and cross-direction/DSP/non-owner ledger are required.
 * Name release must block all new users through port_deallocate; task-map purge
 * must block all new owners through purge. Failed cleanup remains gated. This primitive is not connected to a kernel
 * build or enabled by an option.
 */
#ifndef LLVM_NEXTSTEP_SOUND279_OWNER_STATE_H
#define LLVM_NEXTSTEP_SOUND279_OWNER_STATE_H

#define SND279_ERROR (-1)
#define SND279_PENDING 0
#define SND279_OK 0
#define SND279_CLEANUP_READY 1
#define SND279_DETACHED 1
#define SND279_TEARDOWN_READY 2

struct snd279_owner {
  struct snd279_owner *next;
  unsigned int name;
  unsigned int refs;
  unsigned int state;
};

struct snd279_registry {
  struct snd279_owner *head;
  unsigned int teardown;
};

void snd279_registry_init(struct snd279_registry *registry);
/* Only call on a new or fully detached record, under the caller's lock. */
void snd279_owner_init(struct snd279_owner *owner);
/* False while either records or direction teardown remain. */
int snd279_registry_empty(const struct snd279_registry *registry);
int snd279_owner_add(struct snd279_registry *registry,
                     struct snd279_owner *owner, unsigned int name);
/* A found pointer is borrowed; hold it before dropping the caller's lock. */
struct snd279_owner *snd279_owner_find(struct snd279_registry *registry,
                                       unsigned int name);
int snd279_owner_hold(struct snd279_registry *registry,
                      struct snd279_owner *owner);
/* Close/put report CLEANUP_READY once references drain; the record and name
 * remain reserved. The caller performs owner cleanup, accounting for shared
 * names in every direction, before calling owner_cleanup_done under the lock.
 */
int snd279_owner_close(struct snd279_registry *registry,
                       struct snd279_owner *owner);
int snd279_owner_put(struct snd279_registry *registry,
                     struct snd279_owner *owner);
/* cleanup_done returns TEARDOWN_READY for the last record and blocks new
 * additions until direction cleanup finishes and end_teardown is called. */
int snd279_owner_cleanup_done(struct snd279_registry *registry,
                              struct snd279_owner *owner);
int snd279_registry_end_teardown(struct snd279_registry *registry);
#endif
