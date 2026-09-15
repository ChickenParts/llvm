#include <stdio.h>
static volatile double a=1.5,b=2.25;
static volatile float x=1.5f,y=2.25f;
static volatile long sval=-1234567;
static volatile unsigned long uval=1234567;
static union { unsigned long long bits; double d; } nan64={0x7ff8000000000001ULL};
static union { unsigned long bits; float f; } nan32={0x7fc00001UL};
#ifdef NEGATIVE
#define SUM_EXPECT 3.5
#else
#define SUM_EXPECT 3.75
#endif
int main(void) {
 volatile double n=nan64.d; volatile float q=nan32.f;
 if(a+b!=SUM_EXPECT || b-a!=0.75 || a*b!=3.375 || b/a!=1.5) return 70;
 if(x+y!=3.75f || y-x!=0.75f || x*y!=3.375f || y/x!=1.5f) return 71;
 if(!(a<b) || !(b>a) || a>=b || b<=a || a==b) return 72;
 if(n==n || n<a || n>a || n<=a || n>=a || !(n!=n)) return 73;
 if(q==q || q<x || q>x || q<=x || q>=x || !(q!=q)) return 74;
 if((double)sval!=-1234567.0 || (float)sval!=-1234567.0f || (double)uval!=1234567.0) return 75;
 if((long)a!=1 || (unsigned long)b!=2 || (float)b!=2.25f || (double)y!=2.25) return 76;
puts("SOFTFLOAT PASS"); return 42;
}
