#include "sound279-owner-state.h"
#include <stdio.h>

#define CHECK(x) do { if (!(x)) { \
  fprintf(stderr, "check failed at line %d: %s\n", __LINE__, #x); \
  return 1; } } while (0)

int main(void)
{
  struct snd279_registry registry, other;
  struct snd279_owner a, b, duplicate;

  snd279_registry_init(&registry);
  snd279_registry_init(&other);
  snd279_owner_init(&a);
  snd279_owner_init(&b);
  snd279_owner_init(&duplicate);
  CHECK(snd279_registry_empty(&registry));
  CHECK(snd279_owner_add(&registry, &duplicate, 0) == SND279_ERROR);
  CHECK(snd279_owner_add(&registry, &a, 10) == SND279_OK);
  CHECK(snd279_owner_add(&registry, &b, 20) == SND279_OK);
  CHECK(snd279_owner_add(&other, &a, 30) == SND279_ERROR);
  CHECK(snd279_owner_add(&registry, &duplicate, 10) == SND279_ERROR);
  CHECK(snd279_owner_find(&registry, 10) == &a);
  CHECK(snd279_owner_find(&registry, 20) == &b);
  CHECK(snd279_owner_close(&other, &a) == SND279_ERROR);
  a.refs = ~0U;
  CHECK(snd279_owner_hold(&registry, &a) == SND279_ERROR);
  a.refs = 0;
  CHECK(snd279_owner_hold(&other, &a) == SND279_ERROR);
  CHECK(snd279_owner_hold(&registry, &a) == SND279_OK);
  CHECK(snd279_owner_hold(&registry, &a) == SND279_OK);
  CHECK(snd279_owner_put(&other, &a) == SND279_ERROR);
  CHECK(snd279_owner_close(&registry, &a) == SND279_PENDING);
  CHECK(snd279_owner_close(&registry, &a) == SND279_ERROR);
  CHECK(snd279_owner_find(&registry, 10) == 0);
  CHECK(snd279_owner_hold(&registry, &a) == SND279_ERROR);
  CHECK(snd279_owner_add(&registry, &duplicate, 10) == SND279_ERROR);
  CHECK(snd279_owner_put(&registry, &a) == SND279_PENDING);
  CHECK(snd279_owner_put(&registry, &a) == SND279_DETACHED);
  CHECK(snd279_owner_put(&registry, &a) == SND279_ERROR);
  CHECK(snd279_owner_find(&registry, 20) == &b);
  CHECK(!snd279_registry_empty(&registry));
  CHECK(snd279_owner_close(&registry, &b) == SND279_DETACHED);
  CHECK(snd279_registry_empty(&registry));
  CHECK(snd279_owner_add(&registry, &duplicate, 10) == SND279_OK);
  CHECK(snd279_owner_find(&registry, 10) == &duplicate);
  CHECK(snd279_owner_close(&registry, &duplicate) == SND279_DETACHED);
  CHECK(snd279_registry_empty(&registry));
  puts("sound279 owner-state invariants passed");
  return 0;
}
