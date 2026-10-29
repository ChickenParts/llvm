/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "next31-image.h"
static unsigned char captured[] = {
  0,0,0,0, 0,0,0,116, 0,0,0,0, 0,0,0,22, 0,0,0,0, 0,0,11,241,
  2,32,0,40, 0,0,0,2, 0,0,0,1, 2,32,0,168,
  0,0,0,2, 0,0,1,0, 0,0,0,242, 0,0,0,1, 0,0,0,2,
  0,0,0,1, 0,0,0,0, 0,0,0,1, 0,0,0,64, 0,0,0,2,
  10,32,0,72, 0,0,0,0, 67,114,0,0, 67,128,0,0, 195,114,0,0,
  0,0,0,4, 0,9,0,8, 0,0,60,128, 0,45,62,124
};
static void put(unsigned char *p, unsigned n) {
 p[0]=n>>24;p[1]=n>>16;p[2]=n>>8;p[3]=n;
}
static unsigned get(const unsigned char *p) {
 return (unsigned)p[0]<<24 | (unsigned)p[1]<<16 | (unsigned)p[2]<<8 | p[3];
}
#define CHECK(x) do { if (!(x)) { fprintf(stderr,"line %d: %s\n",__LINE__,#x);exit(1); } } while(0)
static void reject(unsigned char *p, unsigned n) {
 unsigned char before[1024];memcpy(before,p,n);
 CHECK(!Next31NormalizeImage(p,n));CHECK(!memcmp(before,p,n));
}
int main(void) {
 unsigned char b[1024], expected[1024];unsigned i,n;
 memcpy(b,captured,sizeof captured);
 CHECK(Next31NormalizeImage(b,sizeof captured));
 CHECK(get(b+4)==100 && get(b+20)==3053 && get(b+24)==0x02200098);
 CHECK(get(b+28)==2 && get(b+32)==1 && get(b+36)==256 && get(b+40)==242);
 CHECK(!memcmp(b+44,captured+52,20));
 CHECK(!memcmp(b+64,captured+80,36)); /* includes signed height and OOL descriptor/pointer */
 memcpy(expected,b,100);CHECK(Next31NormalizeImage(b,100));CHECK(!memcmp(b,expected,100));
 /* Every truncation, including a header claiming a shorter message. */
 for(n=0;n<sizeof captured;n++) {memcpy(b,captured,sizeof captured);reject(b,n);}
 for(n=24;n<sizeof captured;n++) {memcpy(b,captured,sizeof captured);put(b+4,n);reject(b,n);}
 /* Wrong descriptors, format, dimensions, sample layout, color and data extent. */
 {const unsigned offsets[]={20,24,32,36,40,44,48,52,56,60,64,68,72,76,80,92,96,100,104,108,112};
  const unsigned values[]={3058,0x02200018,2,0x02200098,3,0,0,6,3,2,2,0,65,4,0x0a200038,0,0,0,0x00090010,15487,0};
  for(i=0;i<sizeof offsets/sizeof offsets[0];i++) {memcpy(b,captured,sizeof captured);put(b+offsets[i],values[i]);reject(b,sizeof captured);}
 }
 memcpy(b,captured,sizeof captured);put(b+44,0x7fffffff);reject(b,sizeof captured);
 memcpy(b,captured,sizeof captured);put(b+48,0x7fffffff);reject(b,sizeof captured);
 memcpy(b,captured,sizeof captured);put(b+92,0x7f800000);reject(b,sizeof captured);
 memcpy(b,captured,sizeof captured);put(b+96,0x7fc00000);reject(b,sizeof captured);
 /* Tiny inline image; round channel bytes to Mach word boundary. */
 memcpy(b,captured,sizeof captured);put(b,1);put(b+4,116);put(b+44,4);put(b+48,1);put(b+72,1);
 put(b+100,12);put(b+108,1);b[112]=0xe4;b[113]=0xab;b[114]=0xcd;b[115]=0xef;
 CHECK(Next31NormalizeImage(b,116));CHECK(b[96]==0xe4 && b[97]==0xab && get(b+4)==100);
 /* Three planar RGB channels, uniform OOL ownership and length. */
 memcpy(b,captured,sizeof captured);put(b+4,148);put(b+52,3);put(b+68,2);
 memcpy(b+116,captured+100,16);memcpy(b+132,captured+100,16);
 put(b+128,0x400000);put(b+144,0x500000);
 CHECK(Next31NormalizeImage(b,148));CHECK(get(b+4)==132);
 CHECK(get(b+112)==0x400000 && get(b+128)==0x500000);
 /* Reject mixed channel ownership (old cleanup assumes uniform allocation). */
 memcpy(b,captured,sizeof captured);put(b+4,148);put(b+52,3);put(b+68,2);
 memcpy(b+116,captured+100,16);memcpy(b+132,captured+100,16);put(b+116,12);
 reject(b,148);
 puts("next31 packed image protocol tests PASS");return 0;
}
