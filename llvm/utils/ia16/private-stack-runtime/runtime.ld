/* Flat 16-bit runtime image.  BIOS loads byte zero at physical 7c00 and
 * start.S first normalizes execution to CS=07c0:0005. */
ENTRY(_start)

MEMORY { RAM (rwx) : ORIGIN = 0x0000, LENGTH = 0x10000 }

SECTIONS
{
  .text.boot 0x0000 : { *(.text.boot) } > RAM
  ASSERT(SIZEOF(.text.boot) < 0x0100,
         "runtime.ld: boot entry overlaps return continuation")

  .text.after 0x1100 : { *(.text.after) } > RAM
  ASSERT(SIZEOF(.text.after) < 0x0300,
         "runtime.ld: continuation overlaps private handler")

  .text.isr 0x0200 : { *(.text.isr) } > RAM
  ASSERT(SIZEOF(.text.isr) < 0x0600,
         "runtime.ld: private handler exceeds fixed image slot")

  .text.util 0x0800 : { *(.text.util) } > RAM
  ASSERT(SIZEOF(.text.util) < 0x0080,
         "runtime.ld: utility code overlaps recording vector")

  .text.record 0x0900 : { *(.text.record) } > RAM
  ASSERT(SIZEOF(.text.record) < 0x0120,
         "runtime.ld: recording code exceeds its fixed slot")

  /* Leave room for the entry-bound check in recording_old_vector before the
   * capture prologue consumes its adjacent guard word. */
  .data 0x0a20 : { *(.data .data.*) } > RAM
  .bss 0x0a40 : { *(.bss .bss.* COMMON) } > RAM

  /* The stack grows down.  Guards are outside the usable [bottom, top)
   * range, and the compiler always starts at top-6 for its synthetic frame. */
  .private_stack 0x0b00 : {
    __resident_stack_guard_lo = .;
    SHORT(0xA55A);
    . = ALIGN(2);
    __resident_stack_bottom = .;
    . = . + 0x0200;
    __resident_stack_top = .;
    __resident_stack_guard_hi = .;
    SHORT(0x5AA5);
    . = ALIGN(2);
  } > RAM

  .resident_scratch 0x0e00 : {
    __resident_scratch_guard_lo = .;
    SHORT(0xC33C);
    __resident_irq_scratch = .;
    . = . + 16;
    __resident_scratch_guard_hi = .;
    SHORT(0x3CC3);
    . = ALIGN(2);
  } > RAM

  .capture 0x0f00 : {
    __capture_guard_lo = .;
    SHORT(0xD44D);
    normal_capture = .;
    . = . + 32;
    tail_capture = .;
    . = . + 32;
    __capture_guard_hi = .;
    SHORT(0x4DD4);
    . = ALIGN(2);
  } > RAM

  .boot_signature 0x01fe : { SHORT(0xaa55); } > RAM

  ASSERT((__resident_stack_bottom & 1) == 0,
         "runtime.ld: private stack bottom is not aligned")
  ASSERT((__resident_stack_top & 1) == 0,
         "runtime.ld: private stack top is not aligned")
  ASSERT((__resident_irq_scratch & 1) == 0,
         "runtime.ld: scratch is not aligned")
  ASSERT((__resident_stack_top - __resident_stack_bottom) >= 0x0200,
         "runtime.ld: private stack is too small")
  ASSERT(__resident_irq_scratch >= __resident_stack_top,
         "runtime.ld: scratch overlaps private stack")
  ASSERT((__resident_irq_scratch + 16) <= __resident_scratch_guard_hi,
         "runtime.ld: scratch allocation is too small")
  ASSERT(__capture_guard_hi > tail_capture + 31,
         "runtime.ld: capture buffers are too small")
}
