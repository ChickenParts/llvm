extern void taken(void *), skipped(void *), backwards(void *);
struct snapshot { unsigned regs[15], before_sp, after_sp; unsigned char n, z, v, c, x, path; };
static int check(struct snapshot *p, int z) {
  for (unsigned i = 0; i < 8; i++) if (p->regs[i] != 0x11111110u + i) return 10 + i;
  for (unsigned i = 0; i < 7; i++) {
    unsigned expect = i == 1 ? (unsigned)p : 0x22222220u + i;
    if (p->regs[8 + i] != expect) return 20 + i;
  }
  if (p->before_sp != p->after_sp) return 30;
  if (p->path != (z ? 2 : 1)) return 32;
  if (p->n != 255 || p->z != (z ? 255 : 0) || p->v != 255 || p->c != 255 || p->x != 1) return 31;
  return 0;
}
int main(void) { struct snapshot a, b; taken(&a); int x=check(&a,1); if (x) return x; skipped(&b); x=check(&b,0); if (x) return x; backwards(&a); return check(&a,1); }
