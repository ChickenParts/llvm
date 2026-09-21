_Static_assert(sizeof(char) == 1, "char width");
_Static_assert(sizeof(short) == 2, "short width");
_Static_assert(sizeof(int) == 4, "int width");
_Static_assert(sizeof(long) == 4, "long width");
_Static_assert(sizeof(long long) == 8, "long long width");
_Static_assert(sizeof(void *) == 4, "pointer width");
int subtract(int a, int b) { return a - b; }
__attribute__((noinline)) int callee(int a, int b) { return a + b; }
int twocalls(int a) { int b = callee(a, 7); int c = callee(b, 9); return c + a; }
int indirect(int (*f)(int, int), int a, int b) { return f(a, b); }
int memory(int *p) { return *p += 17; }
