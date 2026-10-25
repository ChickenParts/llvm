/* Authored bounded acceptance fixture; original libc.h supplies syscall ABIs.
 * Its historical qualified-void declarations require the existing #170 mode.
 * This is not a complete syscall, network-delivery or libc conformance test. */
#include <libc.h>
#include <sys/dir.h>
#include <errno.h>
#include "syscall.h"

/* Original timezone.c definitions; tztab is an internal libc provider. */
extern char *timezone(int, int), *tztab(int, int);
extern int syscall(int, ...);

static int equal(const char *a, const char *b) {
  if (!a || !b) return a == b;
  while (*a && *a == *b) { ++a; ++b; }
  return *a == *b;
}

static int emit(const char *s) {
  int n = strlen(s);
  return write(1, s, n) == n;
}

static int zones(void) {
  char **saved = environ;
  char named[] = "TZNAME=ORIGINAL,DST", single[] = "TZNAME=ONE";
  char *names[] = {named, 0}, *one[] = {single, 0}, *empty[] = {0};
  int ok;
  environ = names;
  ok = equal(timezone(300, 0), "ORIGINAL") &&
       equal(timezone(300, 1), "DST") && equal(named, "TZNAME=ORIGINAL,DST");
  environ = one;
  ok = ok && equal(timezone(0, 0), "ONE") && equal(timezone(0, 1), "ONE");
  environ = empty;
  ok = ok && equal(timezone(300, 0), "EST") &&
       equal(timezone(300, 1), "EDT") && equal(tztab(0, 0), "WET") &&
       equal(tztab(61, 0), "GMT-1:01") && equal(tztab(-61, 0), "GMT+1:01");
  environ = saved;
  return ok;
}

static int byte_index(void) {
  unsigned char text[513];
  unsigned int i;
  for (i = 0; i < 512; ++i) text[i] = (i % 255) + 1;
  text[512] = 0;
  for (i = 0; i < 256; ++i) {
    char *want = (char *)text + (i ? i - 1 : 512);
    /* Parentheses select the actual index symbol, not string.h's strchr macro. */
    if ((index)((char *)text, i) != want) return 0;
  }
  return !(index)("abc", 'z') && (index)("", 0) != 0;
}

static int directory(const char *name) {
  struct guarded {
    unsigned long before;
    char bytes[2048];
    unsigned long after;
  } block;
  struct base_guard { unsigned long before; long value; unsigned long after; } base;
  const char *leaf = name;
  unsigned int round;
  int fd, count, offset, seen = 0, dot = 0, dotdot = 0, eof = 0, result = 0;
  while (*name) { if (*name == '/') leaf = name + 1; ++name; }
  fd = open("/private/tmp", O_RDONLY, 0);
  if (fd < 0) return 30;
  block.before = block.after = base.before = base.after = 0x52a137ecUL;
  base.value = 0x13572468L;
  for (round = 0; round < 128; ++round) {
    count = getdirentries(fd, block.bytes, sizeof(block.bytes), &base.value);
    if (count < 0 || count > sizeof(block.bytes) ||
        block.before != 0x52a137ecUL || block.after != 0x52a137ecUL ||
        base.before != 0x52a137ecUL || base.after != 0x52a137ecUL ||
        (!round && base.value != 0)) {
      result = 31; break;
    }
    if (!count) { eof = 1; break; }
    offset = 0;
    while (offset < count) {
      struct direct *d = (struct direct *)(block.bytes + offset);
      int header = sizeof(struct direct) - (MAXNAMLEN + 1);
      if (count - offset < header || !d->d_reclen || (d->d_reclen & 3) ||
          d->d_reclen > count - offset || d->d_namlen > MAXNAMLEN ||
          header + d->d_namlen + 1 > d->d_reclen || d->d_name[d->d_namlen]) {
        result = 33; break;
      }
      if (d->d_fileno) {
        if (equal(d->d_name, ".")) dot = 1;
        if (equal(d->d_name, "..")) dotdot = 1;
        if (equal(d->d_name, leaf)) seen = 1;
      }
      offset += d->d_reclen;
    }
    if (result) break;
  }
  if (!result && (!eof || !seen || !dot || !dotdot)) result = 34;
  if (close(fd) && !result) result = 35;
  errno = 0;
  if (!result && (getdirentries(-1, block.bytes, sizeof(block.bytes), &base.value) != -1 || errno != EBADF)) result = 36;
  return result;
}

static int descriptors(int fd) {
  int duplicate = -1, result = 0, original_flags;
  original_flags = fcntl(fd, F_GETFD, 0);
  if (original_flags < 0 || fcntl(fd, F_SETFD, original_flags | 1) ||
      !(fcntl(fd, F_GETFD, 0) & 1) || fcntl(fd, F_SETFD, original_flags))
    return 40;
  duplicate = fcntl(fd, F_DUPFD, 10);
  if (duplicate < 10) return 41;
  if (lseek(fd, 0L, L_SET) != 0 || lseek(duplicate, 0L, L_INCR) != 0 ||
      write(duplicate, "P", 1) != 1 || lseek(fd, 0L, L_INCR) != 1) result = 42;
  if (close(duplicate) && !result) result = 43;
  errno = 0;
  if (!result && (fcntl(-1, F_GETFD, 0) != -1 || errno != EBADF)) result = 44;
  return result;
}

static int metadata(const char *path) {
  struct stat a;
  struct guarded { unsigned long before; struct stat value; unsigned long after; } b;
  char linkpath[80];
  int i = 0, result = 0;
  b.before = b.after = 0x37f15aecUL;
  if (stat(path, &a) || lstat(path, &b.value) ||
      b.before != 0x37f15aecUL || b.after != 0x37f15aecUL ||
      a.st_ino != b.value.st_ino || a.st_dev != b.value.st_dev ||
      a.st_mode != b.value.st_mode || a.st_size != b.value.st_size ||
      (b.value.st_mode & S_IFMT) != S_IFREG) return 45;
  if (lstat("/private/tmp", &b.value) || (b.value.st_mode & S_IFMT) != S_IFDIR)
    return 46;
  while (path[i] && i < sizeof(linkpath) - 6) { linkpath[i] = path[i]; ++i; }
  if (path[i]) return 47;
  memcpy(linkpath + i, ".link", 6);
  /* Use the already-qualified original generic syscall only for fixture setup;
   * symlink.s is outside this ten-object provider batch. */
  if (syscall(SYS_symlink, path, linkpath, 0, 0, 0, 0)) return 48;
  if (lstat(linkpath, &b.value) || (b.value.st_mode & S_IFMT) != S_IFLNK ||
      b.before != 0x37f15aecUL || b.after != 0x37f15aecUL ||
      stat(linkpath, &b.value) || (b.value.st_mode & S_IFMT) != S_IFREG) result = 49;
  if (unlink(linkpath) && !result) result = 47;
  return result;
}

static int timers(void) {
  struct itimerval armed, zero, saved;
  struct guarded { unsigned long before; struct itimerval value; unsigned long after; } remaining;
  int result = 0;
  memset(&armed, 0, sizeof(armed)); memset(&zero, 0, sizeof(zero));
  armed.it_value.tv_sec = 60;
  remaining.before = remaining.after = 0xa61ec372UL;
  if (setitimer(ITIMER_REAL, &armed, &saved)) return 50;
  if (setitimer(ITIMER_REAL, &zero, &remaining.value)) result = 51;
  else if (remaining.before != 0xa61ec372UL || remaining.after != 0xa61ec372UL ||
           remaining.value.it_value.tv_sec < 0 || remaining.value.it_value.tv_sec > 60 ||
           (!remaining.value.it_value.tv_sec && !remaining.value.it_value.tv_usec) ||
           remaining.value.it_interval.tv_sec || remaining.value.it_interval.tv_usec) result = 52;
  if (setitimer(ITIMER_REAL, &saved, 0) && !result) result = 53;
  errno = 0;
  if (!result && (setitimer(99, &zero, 0) != -1 || errno != EINVAL)) result = 54;
  return result;
}

static int datagram(void) {
  struct sockaddr_in peer;
  int fd, result = 0;
  char message[] = "res217";
  memset(&peer, 0, sizeof(peer));
  peer.sin_family = AF_INET;
  peer.sin_port = 9; /* Target is big-endian; discard port, no reply required. */
  peer.sin_addr.s_addr = 0x80870b01UL; /* Owned guest user-network host 128.135.11.1. */
  fd = socket(AF_INET, SOCK_DGRAM, 0);
  if (fd < 0) return 60;
  if (sendto(fd, message, sizeof(message), 0, (struct sockaddr *)&peer, sizeof(peer)) != sizeof(message)) result = 61;
  if (close(fd) && !result) result = 62;
  errno = 0;
  if (!result && (sendto(-1, message, sizeof(message), 0, (struct sockaddr *)&peer, sizeof(peer)) != -1 || errno != EBADF)) result = 63;
  return result;
}

static int children(int fd) {
  union wait status;
  int parent = getpid(), child, reaped;
  char *memory, bytes[3];
  child = fork();
  if (child < 0) return 70;
  if (!child) {
    if (getpid() == parent) _exit(81);
    memory = malloc(128);
    if (!memory) _exit(82);
    memset(memory, 0x5a, 128);
    if (memory[0] != 0x5a || memory[127] != 0x5a) _exit(83);
    free(memory);
    if (write(fd, "D", 1) != 1) _exit(84);
    _exit(37);
    return 85;
  }
  reaped = wait(&status);
  if (reaped != child || !WIFEXITED(status) || status.w_retcode != 37) return 71;
  memory = malloc(128);
  if (!memory) return 72;
  memset(memory, 0xa5, 128); free(memory);
  child = vfork(); /* The original vfork symbol intentionally branches to fork. */
  if (child < 0) return 73;
  if (!child) {
    if (getpid() == parent || write(fd, "V", 1) != 1) _exit(86);
    _exit(23);
    return 87;
  }
  if (wait(0) != child) return 74;
  if (lseek(fd, 0L, L_SET) != 0 || read(fd, bytes, 3) != 3 ||
      bytes[0] != 'P' || bytes[1] != 'D' || bytes[2] != 'V') return 75;
  errno = 0;
  if (wait(&status) != -1 || errno != ECHILD) return 76;
  return 0;
}

int main(int argc, char **argv) {
  char path[] = "/private/tmp/res217-XXXXXX";
  int fd = -1, result = 0, cleanup = 0;
  if (argc > 1 && equal(argv[1], "indexwide")) {
    char text[] = "abc";
    char *positive = (index)(text, 256);
    char *negative = (index)(text, -256);
    if (!emit(positive == text + 3 ? "NEXT-INDEX-POS256-PASS\n" : "NEXT-INDEX-POS256-FAIL\n") ||
        !emit(negative == text + 3 ? "NEXT-INDEX-NEG256-PASS\n" : "NEXT-INDEX-NEG256-FAIL\n")) return 90;
    if (positive != text + 3 || negative != text + 3) {
      emit("NEXT-INDEX-WIDE-FAIL\n"); return 32;
    }
    return emit("NEXT-INDEX-WIDE-PASS\n") ? 0 : 90;
  }
  if (!zones() || !byte_index()) return 10;
  if (!emit("NEXT-RESIDUAL-ZONES-INDEX-PASS\n")) return 11;
  fd = mkstemp(path);
  if (fd < 0) return 20;
  result = directory(path); if (result) goto done;
  result = descriptors(fd); if (result) goto done;
  result = metadata(path); if (result) goto done;
  result = timers(); if (result) goto done;
  result = datagram(); if (result) goto done;
  if (!emit("NEXT-RESIDUAL-IO-TIMER-SEND-PASS\n")) { result = 64; goto done; }
  result = children(fd); if (result) goto done;
done:
  if (close(fd)) cleanup = 1;
  if (unlink(path)) cleanup = 1;
  if (result) return result;
  if (cleanup) return 88;
  return emit("NEXT-DEFAULTS-RESIDUAL-BOUNDED-PASS\n") ? 0 : 89;
}
