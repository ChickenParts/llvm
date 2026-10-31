#include "sound279-lifecycle.h"
#include <stdio.h>
#define CHECK(x) do { if (!(x)) { fprintf(stderr, "line %d: %s\n", __LINE__, #x); return 1; } } while (0)
int main(void)
{
  struct snd279_lifecycle l;
  struct snd279_name n, duplicate;
  snd279_lifecycle_init(&l);
  snd279_name_init(&n);
  snd279_name_init(&duplicate);
  CHECK(snd279_name_register(&l, &n, 10) == 0);
  CHECK(snd279_name_register(&l, &duplicate, 10) == -1);
  CHECK(snd279_name_acquire(&l, 10) == 0);
  CHECK(snd279_name_acquire(&l, 10) == 0);
  CHECK(snd279_name_acquire(&l, 10) == 0);
  CHECK(snd279_name_drop(&l, 10) == 0);
  CHECK(snd279_name_release_begin(&l, 10) == -1);
  CHECK(snd279_name_drop(&l, 10) == 0);
  CHECK(snd279_name_drop(&l, 10) == 0);
  CHECK(snd279_pin_enter(&l) == 0);
  CHECK(snd279_activity_enter(&l) == 0);
  CHECK(snd279_name_release_begin(&l, 10) == -1);
  CHECK(snd279_activity_leave(&l) == 0);
  CHECK(snd279_name_release_begin(&l, 10) == 0);
  CHECK(snd279_activity_enter(&l) == -1);
  CHECK(snd279_name_acquire(&l, 10) == -1);
  CHECK(snd279_name_register(&l, &duplicate, 10) == -1);
  CHECK(snd279_name_release_done(&l, 10) == 0);
  CHECK(snd279_purge_begin(&l) == -1);
  CHECK(snd279_pin_leave(&l) == 0);
  CHECK(snd279_name_register(&l, &duplicate, 10) == 0);
  CHECK(snd279_activity_enter(&l) == 0);
  CHECK(snd279_purge_begin(&l) == -1);
  CHECK(snd279_activity_leave(&l) == 0);
  CHECK(snd279_purge_begin(&l) == 0);
  CHECK(snd279_activity_enter(&l) == -1);
  CHECK(snd279_purge_begin(&l) == -1);
  CHECK(snd279_purge_done(&l) == 0);
  CHECK(snd279_activity_enter(&l) == 0);
  CHECK(snd279_activity_leave(&l) == 0);
  CHECK(snd279_activity_leave(&l) == -1);
  puts("sound279 lifecycle barriers passed");
  return 0;
}
