// REQUIRES: native
// RUN: %clang -std=c11 -O0 %s -o %t.o0 && %t.o0
// RUN: %clang -std=c11 -O3 %s -o %t.o3 && %t.o3

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE_ORDER __attribute__((scalar_storage_order("little-endian")))
#endif

// Derived from GCC sso-15.c: pointer fields keep their native representation
// even when the enclosing record has reverse scalar storage order.
struct pointer_box {
  int *pointer;
} REVERSE_ORDER;

static struct pointer_box global_pointer;

__attribute__((noinline)) static struct pointer_box make_pointer(int *pointer) {
  struct pointer_box result;
  result.pointer = pointer;
  return result;
}

__attribute__((noinline)) static void write_through_pointer(void) {
  *global_pointer.pointer = 37;
}

// Derived from GCC sso-16.c: nested reverse-order records and unions may be
// returned and assigned by value without changing unaffected byte arrays or
// corrupting the enclosing aggregate at higher optimization levels.
struct native_ip6 {
  union {
    unsigned char bytes[16];
    unsigned int words[4];
  } u;
};

struct reverse_ip6 {
  union {
    unsigned char bytes[16];
  } REVERSE_ORDER u;
} REVERSE_ORDER;

struct native_net {
  unsigned char is_v4;
  union {
    unsigned int addr;
    struct native_ip6 ip6;
  } u;
};

struct reverse_net {
  unsigned char is_v4;
  union {
    struct reverse_ip6 ip6;
    unsigned int addr;
  } REVERSE_ORDER u;
} REVERSE_ORDER;

static struct reverse_ip6 convert_ip6(struct native_ip6 input) {
  struct reverse_ip6 result = {0};
  for (unsigned i = 0; i != 16; ++i)
    result.u.bytes[i] = input.u.bytes[i];
  return result;
}

__attribute__((noinline)) static struct reverse_net
convert_net(struct native_net input) {
  struct reverse_net result = {0};
  result.is_v4 = input.is_v4;
  if (input.is_v4)
    result.u.addr = input.u.addr;
  else
    result.u.ip6 = convert_ip6(input.u.ip6);
  return result;
}

int main(void) {
  int pointed_to = 0;
  global_pointer = make_pointer(&pointed_to);
  write_through_pointer();
  if (pointed_to != 37)
    return 1;

  struct native_net input = {0};
  for (unsigned i = 0; i != 16; ++i)
    input.u.ip6.u.bytes[i] = (unsigned char)(i * 7 + 3);

  struct reverse_net output = convert_net(input);
  if (output.is_v4 != 0)
    return 2;
  for (unsigned i = 0; i != 16; ++i)
    if (output.u.ip6.u.bytes[i] != input.u.ip6.u.bytes[i])
      return 3;

  return 0;
}
