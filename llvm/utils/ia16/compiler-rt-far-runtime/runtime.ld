ENTRY(_start)

SECTIONS
{
  .aux_bang 0x0000 (NOLOAD) : { *(".*!") }
  .aux_amp 0x0000 (NOLOAD) : { *(".*&") }

  /* Claim service code before the broad core .text wildcard. */
  .service 0x0000 : AT(0x0800)
  {
    *(.text.service .text.service.*)
  }

  .core 0x0000 : AT(0x0000)
  {
    KEEP(*(.text.startup))
    *(.text.core .text.core.*)
    *(.text .text.*)
  }

  /* Assembly compiler-rt providers are deliberately in another segment. */
  .runtime 0x0000 : AT(0x3000)
  {
    *(.fartext .fartext.*)
  }

  .data 0x0000 : AT(0x1000)
  {
    *(.data .data.*)
    *(.rodata .rodata.*)
    *(.fardata .fardata.*)
  }
  "__dgroup!" = LOADADDR(.data);

  .bss 0x0200 (NOLOAD) :
  {
    *(.bss .bss.* .sbss .sbss.*)
    *(.farbss .farbss.*)
    *(COMMON)
  }

  .stack 0x1000 (NOLOAD) :
  {
    . += 0x1000;
    __stack_end = .;
  }

  ASSERT(_start == 0x28, "MZ entry offset changed")
  ASSERT(SIZEOF(.core) < 0x800, "core code overlaps service code")
  ASSERT(SIZEOF(.service) < 0x800, "service code overlaps DGROUP")
  ASSERT(SIZEOF(.data) < 0x200, "fixture data overlaps its BSS")
  ASSERT(SIZEOF(.bss) < 0x0e00, "fixture BSS overlaps its stack")
  ASSERT(__stack_end == 0x2000, "fixture stack top changed")
}
