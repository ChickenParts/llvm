/* Unlinked bookkeeping. Every operation must use the same caller-owned lock.
 * Account for every user of a translated name, including replies and regions.
 * Count ingress before copyout until atomic handoff to name references and
 * persistent mapping/region/owner pins. Pins block purge but not release of
 * an unrelated name. A pin alone never authorizes acquiring a name; handoff
 * and name references must be atomic under the same lock. This requires an ingress protocol outside this
 * model; receive-time copyout precedes server registration. Registration and
 * initial acquisition must share one uninterrupted lock transaction, including
 * any failure rollback; caller must not reinitialize an attached record. The release/purge
 * gates remain set through the external operation; call done only on success. */
#ifndef LLVM_NEXTSTEP_SOUND279_LIFECYCLE_H
#define LLVM_NEXTSTEP_SOUND279_LIFECYCLE_H
struct snd279_lifecycle;
struct snd279_name {
  struct snd279_name *next;
  struct snd279_lifecycle *registry;
  unsigned int name, refs, releasing;
};
struct snd279_lifecycle {
  struct snd279_name *names;
  unsigned int activities, pins, purging, releasing;
};
void snd279_lifecycle_init(struct snd279_lifecycle *);
void snd279_name_init(struct snd279_name *);
int snd279_name_register(struct snd279_lifecycle *, struct snd279_name *, unsigned int);
int snd279_name_acquire(struct snd279_lifecycle *, unsigned int);
int snd279_name_drop(struct snd279_lifecycle *, unsigned int);
int snd279_name_release_begin(struct snd279_lifecycle *, unsigned int);
int snd279_name_release_done(struct snd279_lifecycle *, unsigned int);
int snd279_activity_enter(struct snd279_lifecycle *);
int snd279_activity_leave(struct snd279_lifecycle *);
int snd279_pin_enter(struct snd279_lifecycle *);
int snd279_pin_leave(struct snd279_lifecycle *);
int snd279_purge_begin(struct snd279_lifecycle *);
int snd279_purge_done(struct snd279_lifecycle *);
#endif
