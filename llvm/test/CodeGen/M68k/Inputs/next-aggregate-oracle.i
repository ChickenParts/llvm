struct One { char c; };
union U { char c; };
struct Nested { char a; struct One b; char c; };
struct Bits { unsigned short a:12; unsigned short b:8; };
struct One one = { 65 };
union U u = { 66 };
struct Nested nested = { 1, { 2 }, 3 };
struct Bits bits = { 0xabc, 0x5a };
int one_size = sizeof(struct One);
int u_size = sizeof(union U);
int nested_size = sizeof(struct Nested);
int nested_offset = (int)&((struct Nested *)0)->b;
int bits_size = sizeof(struct Bits);
struct Large { int x, y, z; };
struct Large make(int a, int b) { struct Large v; v.x=a; v.y=b; v.z=123; return v; }
extern struct Large ext(int, int);
int call(void) { struct Large v = ext(11, 22); return v.z; }
