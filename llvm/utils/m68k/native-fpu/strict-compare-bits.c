extern unsigned __m68k_strict_cmpdf_bits(unsigned, unsigned, unsigned, unsigned, unsigned);
extern unsigned __m68k_strict_cmpsf_bits(unsigned, unsigned, unsigned);
int main(void) {
  const unsigned d[][2] = {{0,0},{0x80000000,0},{0x3ff00000,0},{0xbff00000,0},
                           {0x7ff00000,0},{0xfff00000,0},{0x7ff80000,1},{0x7ff00000,1}};
  const int rank[] = {2,2,3,1,4,0};
  for (unsigned mode = 0; mode < 4; ++mode) {
    unsigned fpcr = 0x40 | (mode << 4);
    __asm__ volatile("fmove.l %0, %%fpcr" :: "d"(fpcr) : "memory");
    for (unsigned s=0; s<2; ++s) for (unsigned i=0; i<8; ++i) for (unsigned j=0; j<8; ++j) {
      unsigned initial=0x055a5510, observed, control;
      __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
      unsigned got=__m68k_strict_cmpdf_bits(d[i][0],d[i][1],d[j][0],d[j][1],s);
      __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(observed), "=d"(control) :: "memory");
      unsigned expected = i>=6 || j>=6 ? 8 : rank[i]<rank[j] ? 1 : rank[i]==rank[j] ? 2 : 4;
      unsigned cc = expected==8 ? 0x01000000 : expected==1 ? 0x08000000 : expected==2 ? 0x04000000 : 0;
      unsigned exception = (i==7 || j==7) ? 0x4080 : (expected==8 && s) ? 0x2080 : 0;
      if (got!=expected || observed!=(0x005a0010 | cc | exception) || control!=fpcr) return 1;
    }
    unsigned initial=0, observed;
    __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(initial) : "memory");
    unsigned got=__m68k_strict_cmpsf_bits(0x7f800001,0x7fc00001,0);
    __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(observed) :: "memory");
    if (got!=8 || (observed & 0x0f00ff80)!=0x01004080) return 2;
  }
  return 0;
}
