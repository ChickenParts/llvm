ENTRY(_start)

SECTIONS
{
  /* SEG16 companion sections must not become ordinary near code or data. */
  .aux_bang 0x0000 (NOLOAD) : { *(".*!") }
  .aux_amp 0x0000 (NOLOAD) : { *(".*&") }

  /* Keep the entry at a nonzero link offset so MZ must preserve CS:IP. */
  .text 0x0000 : AT(0x0000)
  {
    KEEP(*(.text.startup))
    *(.text .text.*)
  }

  /* A separate load segment starts at origin 0x800 and preserves near VMA. */
  .farservice 0x0020 : AT(0x0820) { *(.farservice) }

  /* Code and DGROUP are separate near segments with the same VMA origin. */
  .data 0x0000 : AT(0x1000)
  {
    *(.data .data.*)
    *(.rodata .rodata.*)
  }
  "__dgroup!" = LOADADDR(.data);

  .bss 0x0100 (NOLOAD) :
  {
    *(.bss .bss.* .sbss .sbss.*)
    *(COMMON)
  }

  /* An explicit four KB near stack lives in the upper part of DGROUP. */
  .stack 0x1000 (NOLOAD) :
  {
    . += 0x1000;
    __stack_end = .;
  }

  ASSERT(_start == 0x28, "MZ entry offset changed")
  ASSERT(SIZEOF(.data) < 0x100, "fixture data overlaps its BSS")
  ASSERT(SIZEOF(.bss) < 0x0f00, "fixture BSS overlaps its stack")
  ASSERT(__stack_end == 0x2000, "fixture stack top changed")
}
