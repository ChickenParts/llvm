#pragma pack(1)
struct Pragma { char c; short s; };
#pragma pack()
int pragma_size = sizeof(struct Pragma);
int pragma_offset = (int)&((struct Pragma *)0)->s;
struct Zero { unsigned short a:3; unsigned short :0; unsigned short b:3; };
struct Zero zero = { 5, 3 };
struct One { char c; };
struct One ret_one(int x) { struct One v; v.c = x; return v; }
extern struct One ext_one(int);
int call_one(void) { struct One v = ext_one(42); return v.c; }
struct Six { short a, b, c; };
struct Six ret_six(int x) { struct Six v; v.a = x; v.b = 2; v.c = 3; return v; }
extern struct Six ext_six(int);
int call_six(void) { struct Six v = ext_six(77); return v.c; }

union CharUnion { char c; };
struct CharNested { struct One inner; };
union CharUnion ret_union(int x) { union CharUnion v; v.c = x; return v; }
struct CharNested ret_nested(int x) { struct CharNested v; v.inner.c = x; return v; }
