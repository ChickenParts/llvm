/* C23 runtime regression: use the standard 8086 boot fixture to call test().
 * Exit through QEMU isa-debug-exit: 33 is success, 37 is a mismatch.
 * The neighboring bytes are deliberately nonzero to detect widened reads.
 */
#include <ia16intrin.h>
typedef unsigned char u8;
typedef signed char i8;
typedef unsigned short u16;
typedef short i16;
typedef unsigned long u32;
typedef long i32;
unsigned short status;
struct __attribute__((packed)) Bytes { u8 value; u8 sentinel[3]; };
struct __attribute__((packed)) Words { u16 value, sentinel; };
static struct Bytes bytes = {0x81, {0x53, 0xa7, 0xc9}};
static struct Words words = {0x8016, 0x0021};
static u32 wide = 0xa7318016UL;
__attribute__((noinline)) u32 z8(const u8 __far *p) { return *p; }
__attribute__((noinline)) i32 s8(const i8 __far *p) { return *p; }
__attribute__((noinline)) u32 z16(const u16 __far *p) { return *p; }
__attribute__((noinline)) i32 s16(const i16 __far *p) { return *p; }
__attribute__((noinline)) u32 l32(const u32 __far *p) { return *p; }
__attribute__((noinline)) u32 entry(u16 segment, const u16 __far *p) {
  return ((u32)segment << 16) | *p;
}
void test(void) {
  bool ok = z8((const u8 __far *)&bytes.value) == 0x81UL &&
            s8((const i8 __far *)&bytes.value) == -127L &&
            z16((const u16 __far *)&words.value) == 0x8016UL &&
            s16((const i16 __far *)&words.value) == -32746L &&
            l32((const u32 __far *)&wide) == 0xa7318016UL &&
            entry(0x2201, (const u16 __far *)&words.value) == 0x22018016UL;
  bytes.value = 0x16;
  words.value = 0x16;
  ok = ok && s8((const i8 __far *)&bytes.value) == 22L &&
       s16((const i16 __far *)&words.value) == 22L &&
       entry(0x2201, (const u16 __far *)&words.value) == 0x22010016UL;
  __builtin_ia16_outb(0xf4, ok ? 0x10 : 0x12);
  for (;;) {}
}
