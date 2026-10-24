/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
extern void *malloc(unsigned int);
extern void free(void *);
extern int write(int, const char *, unsigned int);
extern unsigned int task_self_;
extern int port_allocate(unsigned int, unsigned int *);
extern int port_deallocate(unsigned int, unsigned int);
extern void *ur_cthread_self(void);
extern void cthread_set_self(void *);

int main(void) {
  static const char success[] = "NEXT-STATIC-ALLOC-PORT-OK\n";
  void *self = ur_cthread_self();
  unsigned int i;
  if (!self) return 1;
  cthread_set_self(self);
  if (ur_cthread_self() != self) return 2;
  unsigned char *p = malloc(128);
  if (!p) return 3;
  for (i = 0; i < 128; ++i) p[i] = (unsigned char)(i ^ 0x5a);
  for (i = 0; i < 128; ++i)
    if (p[i] != (unsigned char)(i ^ 0x5a)) return 4;
  unsigned int port = 0;
  if (port_allocate(task_self_, &port) || !port) return 5;
  if (port_deallocate(task_self_, port)) return 6;
  free(p);
  return write(1, success, sizeof(success)-1) == sizeof(success)-1 ? 0 : 7;
}
