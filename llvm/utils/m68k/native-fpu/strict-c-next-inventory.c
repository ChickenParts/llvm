// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#pragma STDC FENV_ACCESS ON
extern float source(float);
extern double sourced(double);
struct pair { float value; int tag; };
#if CASE == 1
int test(float x,float y) { return (int)(x + y); }
#elif CASE == 2
long long test(double x) { return (long long)x; }
#elif CASE == 3
float test(float x,float y) { float a=x+y; volatile float z=a; return z+x; }
#elif CASE == 4
float test(float x) { float a=x<0.0f ? x : -x; return a+1.0f; }
#elif CASE == 5
float test(float x,float y) { float a=source(x); return a<y ? a : x+y; }
#elif CASE == 6
float test(float x,float y,int n) { float a=x+y; return n ? __builtin_roundf(a) : -x; }
#elif CASE == 7
float test(float x,float y) { float a=x+y; float b=source(a); return b+a; }
#elif CASE == 8
float test(float x,float y) { float a=x+y; return a ? a : x; }
#elif CASE == 9
double test(float x, double y) { double a=(double)x; return a+y; }
#elif CASE == 10
float test(double x) { return (float)x + 1.0f; }
#elif CASE == 11
float test(int n) { return (float)n + (float)n; }
#elif CASE == 12
float test(float x,float y) { return __builtin_copysignf(x+y,x); }
#elif CASE == 13
struct pair test(float x) { return (struct pair){x+1.0f,3}; }
#elif CASE == 14
float test(float x,float y,int n) { float a[2]={x,y}; float r=a[n&1]+a[(n+1)&1]; return r; }
#elif CASE == 15
double test(float x, float y) { return (double)(x+y); }
#elif CASE == 16
float test(float x) { return source(x)+source(x); }
#elif CASE == 17
float test(float x,float y) { return x < y ? x+y : x-y; }
#elif CASE == 18
float test(float x,float y) { float a=x+y; return source(a)+a; }
#elif CASE == 19
float test(float x) { float a=source(x); return a+a; }
#elif CASE == 20
unsigned long long test(double x) { return (unsigned long long)(x+0.5); }
#endif
