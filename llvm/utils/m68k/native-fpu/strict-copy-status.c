extern int call_copy_leaf(unsigned,unsigned,unsigned);
extern void copy32(unsigned,unsigned,unsigned *,unsigned *);
extern void copy64(unsigned *,unsigned *,unsigned *,unsigned *);
int main(void) {
 unsigned zero=0,bits=0,status=0, a[2]={0x7ff00000,1}, b[2]={0x3ff00000,0}, out[2]={0,0};
 __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
 copy32(0x7f800001,0x3f800000,&bits,&status);
 if(bits!=0x7fc00001 || (status&0xff80)!=0x4080) return 1;
 __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
 copy64(a,b,out,&status);
 if(out[0]!=0x7ff80000 || out[1]!=1 || (status&0xff80)!=0x4080) return 2;
 __asm__ volatile("fmove.l %0, %%fpsr" :: "d"(zero) : "memory");
 call_copy_leaf(0,0x3fc00000,0x7f800001);
 __asm__ volatile("fmove.l %%fpsr, %0" : "=d"(status) :: "memory");
 if ((status&0xff80)!=0x4080) return 3;
 return 0;
}
