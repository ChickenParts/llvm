// REQUIRES: native
// RUN: %clang -std=gnu11 -O0 %s -o %t.o0 && %t.o0
// RUN: %clang -std=gnu11 -O3 %s -o %t.o3 && %t.o3

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
#define REVERSE_ORDER __attribute__((scalar_storage_order("big-endian")))
#else
#define REVERSE_ORDER __attribute__((scalar_storage_order("little-endian")))
#endif

struct packet {
  unsigned int length;
  unsigned int words[];
} REVERSE_ORDER;

static struct packet packet = {
    0x01020304u,
    {0x11223344u, 0x55667788u},
};

#if __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
static const unsigned char expected[12] = {
    0x01, 0x02, 0x03, 0x04,
    0x11, 0x22, 0x33, 0x44,
    0x55, 0x66, 0x77, 0x88,
};
#else
static const unsigned char expected[12] = {
    0x04, 0x03, 0x02, 0x01,
    0x44, 0x33, 0x22, 0x11,
    0x88, 0x77, 0x66, 0x55,
};
#endif

int main(void) {
  return __builtin_memcmp(&packet, expected, sizeof(expected)) != 0;
}
