#pragma pack(1)
struct P { char c; short s; };
#pragma pack()
struct P p = { 1, 0x2345 };
int p_size = sizeof(struct P);
int p_offset = (int)&((struct P *)0)->s;
struct __attribute__((packed)) A { char c; short s; };
struct __attribute__((aligned(4))) B { char c; };
int a_size = sizeof(struct A);
int b_size = sizeof(struct B);
