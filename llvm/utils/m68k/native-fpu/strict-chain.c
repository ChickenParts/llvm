extern int chain_nan(unsigned,unsigned,unsigned *,unsigned *,unsigned *);
extern int chain_round(unsigned,unsigned,unsigned *,unsigned *);
extern int chain_double_test(unsigned,unsigned,unsigned,unsigned,unsigned *);
extern int chain_width_test(unsigned,unsigned *);
extern int chain_muldiv_test(unsigned,unsigned);
extern int chain_sqrt_test(unsigned);
extern int chain_double_muldiv_test(unsigned,unsigned,unsigned,unsigned);
int main(void) {
  unsigned fpcr=0x60, zero=0, before=0, between=0, after=0, bits=0;
  __asm__ volatile("fmove.l %0, %%fpcr\n\tfmove.l %1, %%fpsr" :: "d"(fpcr), "d"(zero) : "memory");
  int r=chain_nan(0x7f800001,0x3f800000,&before,&between,&after);
  if(r!=0 || (before&0xff80)!=0 || (between&0xff80)!=0x4080 || (after&0xff80)!=0x2080) return 1;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  r=chain_round(0x3f800000,0x33800000,&bits,&between);
  __asm__ volatile("fmove.l %%fpsr, %0\n\tfmove.l %%fpcr, %1" : "=d"(after), "=d"(fpcr) :: "memory");
  if(r!=1 || bits!=0x3f800001 || (between&0xfff8)!=0x0208 || !(after&8) || fpcr!=0x60) return 2;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  r=chain_double_test(0x40000000,0,0x40000000,0,&between);
  if(r!=2 || (between&0xff80)!=0) return 3;
  __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
  r=chain_width_test(0x7f800001,&between);
  __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(after) :: "memory");
  if(r!=0 || (between&0xff80)!=0x4080 || (after&0xff80)!=0x2080) return 4;
  if(chain_muldiv_test(0x3fc00000,0x40000000)!=1) return 5;
  if(chain_sqrt_test(0x40800000)!=2) return 6;
  if(chain_double_muldiv_test(0x3ff80000,0,0x40000000,0)!=1) return 7;
  return 0;
}
