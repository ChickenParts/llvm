/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
/* Guest-runnable libdb smoke fixture (maintained overlay, not archived).
 * Uses the actual original public db.h Database/Data interface.
 * The caller owns every key/content buffer; dbFetch never allocates output
 * buffers. Guest usage: libdb-smoke <db-base-path>. */
#include <db.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef SUCCESS
#define SUCCESS 1
#endif
#ifndef FAILURE
#define FAILURE 0
#endif

#define BULK_COUNT 100
#define BULK_VALUE_LEN 80
#define KEY_BUF_LEN 256
#define VAL_BUF_LEN 256

static void fail_msg(const char *what, int rc)
{
  fprintf(stderr, "libdb-smoke: %s failed rc=%d\n", what, rc);
  exit(1);
}

#ifdef NEXT_LIBDB_DIAGNOSTIC_PHASES
static void report_phase(const char *name, int index)
{
  fprintf(stderr, "LLVM-NEXTSTEP-LIBDB-SMOKE-PHASE %s index=%d\n", name, index);
}
#define DB_PHASE(name, index) report_phase((name), (index))
#else
#define DB_PHASE(name, index) ((void)0)
#endif

static void check_success(int rc, const char *what)
{
  /* Buffered stores/deletes can return a nonzero leaf-flag value, not 1. */
  if (rc == FAILURE)
    fail_msg(what, rc);
}

static void check_failure(int rc, const char *what)
{
  if (rc != FAILURE) {
    fprintf(stderr, "libdb-smoke: %s expected FAILURE(0) got rc=%d\n",
            what, rc);
    exit(1);
  }
}

static void make_bulk_key(int index, char *buf, unsigned short *lenp)
{
  /* Distinct NUL-terminated keys; caller passes the explicit length. */
  sprintf(buf, "bulk-%03d", index);
  *lenp = (unsigned short)strlen(buf);
}

static void make_bulk_value(int index, char *buf)
{
  int i;
  /* 80-byte deterministic payload so reopen verification is exact. */
  for (i = 0; i < BULK_VALUE_LEN; i++)
    buf[i] = (char)('0' + ((index + i) % 10));
}

int main(int argc, char *argv[])
{
  static const char bin_key[] = {'b', 'i', 'n', '\0', 'k', 'e', 'y'};
  static const char bin_val[] = {'v', 'a', 'l', '\0', 'u', 'e', '!'};
  static const char bin_val2[] = {'V', 'A', 'L', '\0', 'U', 'E', '?', '?'};
  static const char missing_name[] = "no-such-libdb-key";
  static const char del_name[] = "temp-delete-key";
  static const char del_val[] = "temp-value";
  char kbuf[KEY_BUF_LEN];
  char vbuf[VAL_BUF_LEN];
  char fk[KEY_BUF_LEN];
  char fv[VAL_BUF_LEN];
  char bulk_key[64];
  char bulk_val[BULK_VALUE_LEN];
  char bulk_expect[BULK_VALUE_LEN];
  Data d;
  Data f;
  Data m;
  Data t;
  Data b;
  Database *db;
  unsigned short key_len;
  int i;
  int rc;
  char *base;

  if (argc != 2 || argv[1] == 0 || argv[1][0] == '\0') {
    fprintf(stderr, "usage: %s <db-base-path>\n",
            argc > 0 ? argv[0] : "libdb-smoke");
    return 1;
  }
  base = argv[1];

  /* Create then open a fresh database at the guest-supplied base path. */
  DB_PHASE("dbExists", 0);
  if (dbExists(base)) {
    DB_PHASE("dbUnlink-existing", 0);
    check_success(dbUnlink(base), "dbUnlink(existing)");
    DB_PHASE("dbUnlink-existing-done", 0);
  }
  DB_PHASE("dbCreate", 0);
  check_success(dbCreate(base), "dbCreate");
  DB_PHASE("dbCreate-done", 0);
  DB_PHASE("dbInit-create", 0);
  db = dbInit(base);
  if (db == 0) {
    fprintf(stderr, "libdb-smoke: dbInit(create) returned null\n");
    return 1;
  }
  DB_PHASE("dbInit-create-done", 0);

  /* Store an embedded-NUL key/value using explicit lengths. */
  memcpy(kbuf, bin_key, sizeof(bin_key));
  memcpy(vbuf, bin_val, sizeof(bin_val));
  d.k.s = kbuf;
  d.k.n = (unsigned short)sizeof(bin_key);
  d.c.s = vbuf;
  d.c.n = (unsigned short)sizeof(bin_val);
  DB_PHASE("dbStore-binary", 0);
  check_success(dbStore(db, &d), "dbStore(binary)");
  DB_PHASE("dbStore-binary-done", 0);

  /* Fetch it back with fresh adequately sized caller-owned buffers. */
  memcpy(fk, bin_key, sizeof(bin_key));
  f.k.s = fk;
  f.k.n = (unsigned short)sizeof(bin_key);
  f.c.s = fv;
  f.c.n = (unsigned short)sizeof(fv);
  DB_PHASE("dbFetch-binary", 0);
  check_success(dbFetch(db, &f), "dbFetch(binary)");
  DB_PHASE("dbFetch-binary-done", 0);
  if (f.c.n != (unsigned short)sizeof(bin_val) ||
      memcmp(fv, bin_val, sizeof(bin_val)) != 0) {
    fprintf(stderr, "libdb-smoke: binary record mismatch\n");
    return 1;
  }

  /* Overwrite the same binary key and verify the new value. */
  memcpy(kbuf, bin_key, sizeof(bin_key));
  memcpy(vbuf, bin_val2, sizeof(bin_val2));
  d.k.s = kbuf;
  d.k.n = (unsigned short)sizeof(bin_key);
  d.c.s = vbuf;
  d.c.n = (unsigned short)sizeof(bin_val2);
  DB_PHASE("dbStore-binary-overwrite", 0);
  check_success(dbStore(db, &d), "dbStore(binary-overwrite)");
  DB_PHASE("dbStore-binary-overwrite-done", 0);
  memcpy(fk, bin_key, sizeof(bin_key));
  f.k.s = fk;
  f.k.n = (unsigned short)sizeof(bin_key);
  f.c.s = fv;
  f.c.n = (unsigned short)sizeof(fv);
  DB_PHASE("dbFetch-binary-overwrite", 0);
  check_success(dbFetch(db, &f), "dbFetch(binary-overwrite)");
  DB_PHASE("dbFetch-binary-overwrite-done", 0);
  if (f.c.n != (unsigned short)sizeof(bin_val2) ||
      memcmp(fv, bin_val2, sizeof(bin_val2)) != 0) {
    fprintf(stderr, "libdb-smoke: binary overwrite mismatch\n");
    return 1;
  }

  /* Missing-key fetch must report FAILURE. */
  memcpy(fk, missing_name, sizeof(missing_name));
  m.k.s = fk;
  m.k.n = (unsigned short)strlen(missing_name);
  m.c.s = fv;
  m.c.n = (unsigned short)sizeof(fv);
  DB_PHASE("dbFetch-missing", 0);
  rc = dbFetch(db, &m);
  DB_PHASE("dbFetch-missing-done", 0);
  check_failure(rc, "dbFetch(missing)");

  /* Delete behavior on a separate record; keep the binary record live. */
  memcpy(kbuf, del_name, sizeof(del_name));
  memcpy(vbuf, del_val, sizeof(del_val));
  t.k.s = kbuf;
  t.k.n = (unsigned short)strlen(del_name);
  t.c.s = vbuf;
  t.c.n = (unsigned short)strlen(del_val);
  DB_PHASE("dbStore-delete-temp", 0);
  check_success(dbStore(db, &t), "dbStore(delete-temp)");
  DB_PHASE("dbStore-delete-temp-done", 0);
  DB_PHASE("dbDelete", 0);
  check_success(dbDelete(db, &t), "dbDelete");
  DB_PHASE("dbDelete-done", 0);
  memcpy(fk, del_name, sizeof(del_name));
  f.k.s = fk;
  f.k.n = (unsigned short)strlen(del_name);
  f.c.s = fv;
  f.c.n = (unsigned short)sizeof(fv);
  DB_PHASE("dbFetch-after-delete", 0);
  rc = dbFetch(db, &f);
  DB_PHASE("dbFetch-after-delete-done", 0);
  check_failure(rc, "dbFetch(after-delete)");

  /* Bulk load: 100 distinct keys each with an 80-byte content buffer. */
  for (i = 0; i < BULK_COUNT; i++) {
    make_bulk_key(i, bulk_key, &key_len);
    make_bulk_value(i, bulk_val);
    memcpy(kbuf, bulk_key, key_len);
    memcpy(vbuf, bulk_val, BULK_VALUE_LEN);
    b.k.s = kbuf;
    b.k.n = key_len;
    b.c.s = vbuf;
    b.c.n = BULK_VALUE_LEN;
    DB_PHASE("dbStore-bulk", i);
    check_success(dbStore(db, &b), "dbStore(bulk)");
    DB_PHASE("dbStore-bulk-done", i);
  }

  /* Close the descriptor and reopen at the same base path. */
  DB_PHASE("dbClose-before-reopen", 0);
  check_success(dbClose(db), "dbClose");
  DB_PHASE("dbClose-before-reopen-done", 0);
  DB_PHASE("dbInit-reopen", 0);
  db = dbInit(base);
  if (db == 0) {
    fprintf(stderr, "libdb-smoke: dbInit(reopen) returned null\n");
    return 1;
  }
  DB_PHASE("dbInit-reopen-done", 0);

  /* Re-verify the overwritten binary record with fresh buffers. */
  memcpy(fk, bin_key, sizeof(bin_key));
  f.k.s = fk;
  f.k.n = (unsigned short)sizeof(bin_key);
  f.c.s = fv;
  f.c.n = (unsigned short)sizeof(fv);
  DB_PHASE("dbFetch-after-reopen", 0);
  check_success(dbFetch(db, &f), "dbFetch(binary-after-reopen)");
  DB_PHASE("dbFetch-after-reopen-done", 0);
  if (f.c.n != (unsigned short)sizeof(bin_val2) ||
      memcmp(fv, bin_val2, sizeof(bin_val2)) != 0) {
    fprintf(stderr, "libdb-smoke: binary record mismatch after reopen\n");
    return 1;
  }

  /* Re-verify every bulk record with fresh key/value buffers. */
  for (i = 0; i < BULK_COUNT; i++) {
    make_bulk_key(i, bulk_key, &key_len);
    make_bulk_value(i, bulk_expect);
    memcpy(fk, bulk_key, key_len);
    f.k.s = fk;
    f.k.n = key_len;
    f.c.s = fv;
    f.c.n = (unsigned short)sizeof(fv);
    DB_PHASE("dbFetch-bulk-after-reopen", i);
    check_success(dbFetch(db, &f), "dbFetch(bulk-after-reopen)");
    DB_PHASE("dbFetch-bulk-after-reopen-done", i);
    if (f.c.n != BULK_VALUE_LEN ||
        memcmp(fv, bulk_expect, BULK_VALUE_LEN) != 0) {
      fprintf(stderr, "libdb-smoke: bulk record %d mismatch\n", i);
      return 1;
    }
  }

  DB_PHASE("dbClose-final", 0);
  check_success(dbClose(db), "dbClose(final)");
  DB_PHASE("dbClose-final-done", 0);
  printf("LLVM-NEXTSTEP-LIBDB-SMOKE-PASS bulk=%d value_len=%d\n",
         BULK_COUNT, BULK_VALUE_LEN);
  return 0;
}
