struct A { char c; short s; } __attribute__((packed));
struct B { char c; } __attribute__((aligned(4)));
int a_size = sizeof(struct A);
int b_size = sizeof(struct B);
