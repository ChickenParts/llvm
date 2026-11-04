// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

typedef unsigned short word;
typedef unsigned long dword;
[[clang::ia16_far]] extern dword __attribute__((pascal)) get_version(void);
[[clang::ia16_far]] extern word __attribute__((pascal)) get_current_task(void);
[[clang::ia16_far]] extern word __attribute__((pascal)) get_stock_object(word);
[[clang::ia16_far]] extern dword __attribute__((pascal)) get_sys_color(word);
[[clang::ia16_far]] extern word __attribute__((pascal)) message_box(word, const char __far *, const char __far *, word);
typedef dword (__far *version_pointer)(void) __attribute__((pascal));
#ifdef CDECL
[[clang::ia16_far]] extern int __attribute__((cdecl)) wsprintf(char __far *, const char __far *, ...);
static char formatted[32];
#endif
#ifdef INDIRECT
static version_pointer volatile imported_pointer = get_version;
#endif

static void out_byte(word port, unsigned char value) {
  __asm__ volatile("outb %0, %1" : : "a"(value), "d"(port));
}
static unsigned char in_byte(word port) {
  unsigned char value;
  __asm__ volatile("inb %1, %0" : "=a"(value) : "d"(port));
  return value;
}
static void serial_init(void) {
  out_byte(0x3fb, 0x80); out_byte(0x3f8, 1); out_byte(0x3f9, 0);
  out_byte(0x3fb, 3); out_byte(0x3fa, 7); out_byte(0x3fc, 3);
}
static void trace(const char *p) {
  while (*p) {
    while (!(in_byte(0x3fd) & 0x20)) {}
    out_byte(0x3f8, (unsigned char)*p++);
  }
}
[[noreturn]] void probe_main(void) {
  serial_init();
#if defined(CDECL)
  trace("LLVM-NE297-CDECL-BEGIN\r\n");
  dword version = get_version();
#elif defined(INDIRECT)
  trace("LLVM-NE295-INDIRECT-BEGIN\r\n");
  dword version = imported_pointer();
#else
  trace("LLVM-NE295-DIRECT-BEGIN\r\n");
  dword version = get_version();
#endif
  trace("VERSION-RETURNED\r\n");
  word task = get_current_task();
  trace("TASK-RETURNED\r\n");
  word stock = get_stock_object(0);
  trace("STOCK-RETURNED\r\n");
  if (!version || !task || !stock) {
    trace("LLVM-NE295-FAIL\r\n");
    __asm__ volatile("movw $0x4c01, %%ax; lcallw $\"dos3call!\"@SEG16, $dos3call" : : : "ax", "memory");
    __builtin_unreachable();
  }
  (void)get_sys_color(15);
  trace("LLVM-NE295-IMPORTS-PASS\r\n");
#ifdef CDECL
  int count = wsprintf((char __far *)formatted, (const char __far *)"LLVM C %d", 297);
  const char *expected = "LLVM C 297";
  word pos = 0;
  while (pos < sizeof("LLVM C 297") && formatted[pos] == expected[pos])
    ++pos;
  if (count != 10 || pos != sizeof("LLVM C 297")) {
    trace("LLVM-NE297-CDECL-FAIL\r\n");
    __asm__ volatile("movw $0x4c01, %%ax; lcallw $\"dos3call!\"@SEG16, $dos3call" : : : "ax", "memory");
    __builtin_unreachable();
  }
  trace("LLVM-NE297-WSPRINTF-PASS\r\n");
#endif
  word result = message_box(0, (const char __far *)"LLVM NE imports work",
#if defined(CDECL)
                            (const char __far *)"LLVM 297 cdecl",
#elif defined(INDIRECT)
                            (const char __far *)"LLVM 295 indirect",
#else
                            (const char __far *)"LLVM 295 direct",
#endif
                            0);
  if (result != 1) {
    trace("LLVM-NE295-FAIL\r\n");
    __asm__ volatile("movw $0x4c01, %%ax; lcallw $\"dos3call!\"@SEG16, $dos3call" : : : "ax", "memory");
    __builtin_unreachable();
  }
#if defined(CDECL)
  trace("LLVM-NE297-CDECL-PASS\r\n");
#elif defined(INDIRECT)
  trace("LLVM-NE295-INDIRECT-PASS\r\n");
#else
  trace("LLVM-NE295-DIRECT-PASS\r\n");
#endif
  __asm__ volatile("movw $0x4c00, %%ax; lcallw $\"dos3call!\"@SEG16, $dos3call" : : : "ax", "memory");
  __builtin_unreachable();
}
