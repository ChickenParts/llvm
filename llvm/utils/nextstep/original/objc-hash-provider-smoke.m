/* Authored fixture for the original C hashtable APIs and global prototypes. */
#import "hashtable.h"
extern void free(void *);
extern int write(int, const void *, unsigned int);
extern int sprintf(char *, const char *, ...);

static int equal(const char *a, const char *b) {
  if (!a || !b) return a == b;
  while (*a && *a == *b) { ++a; ++b; }
  return *a == *b;
}

int main(void) {
  static const char input[] = "NeXT-original-buffer";
  static const char pass[] = "NEXT-OBJC-HASH-PROVIDERS-PASS\n";
  char *copy = NXCopyStringBuffer(input);
  char keys[40][16], probe[16];
  NXHashTable *table, *duplicate;
  NXHashState state;
  void *item;
  unsigned int i, count = 0;
  if (!copy || copy == input || !equal(copy, input)) return 1;
  copy[0] = 'n';
  if (input[0] != 'N') return 2;
  free(copy);
  copy = NXCopyStringBuffer("");
  if (!copy || copy[0]) return 3;
  free(copy);
  table = NXCreateHashTable(NXStrPrototype, 1, 0);
  if (!table || NXCountHashTable(table)) return 4;
  for (i = 0; i < 40; ++i) {
    sprintf(keys[i], "key-%u", i);
    if (NXHashInsert(table, keys[i])) return 5;
  }
  if (NXCountHashTable(table) != 40 || NXHashGet(table, "absent")) return 6;
  for (i = 0; i < 40; ++i) {
    sprintf(probe, "key-%u", i);
    if (NXHashGet(table, probe) != keys[i] || !NXHashMember(table, probe))
      return 7;
  }
  state = NXInitHashState(table);
  while (NXNextHashState(table, &state, &item)) {
    if (!item || ++count > 40 || NXHashGet(table, item) != item) return 8;
  }
  if (count != 40) return 9;
  duplicate = NXCopyHashTable(table);
  if (!duplicate || !NXCompareHashTables(table, duplicate)) return 10;
  for (i = 0; i < 40; i += 2) {
    sprintf(probe, "key-%u", i);
    if (NXHashRemove(table, probe) != keys[i] || NXHashGet(table, probe))
      return 11;
  }
  if (NXCountHashTable(table) != 20 || NXCountHashTable(duplicate) != 40)
    return 12;
  NXFreeHashTable(duplicate);
  NXEmptyHashTable(table);
  if (NXCountHashTable(table)) return 13;
  NXFreeHashTable(table);
  return write(1, pass, sizeof(pass) - 1) == sizeof(pass) - 1 ? 0 : 14;
}
