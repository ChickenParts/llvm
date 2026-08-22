/*
 * Bootstrap linker script for a single-segment classic 68K Macintosh
 * application.  The resulting ELF file is an inspectable intermediate; run
 * llvm-mac68k-pack to serialize .mac68k.code as CODE 0/CODE 1 resources.
 */
OUTPUT_FORMAT("elf32-m68k")
OUTPUT_ARCH(m68k)
ENTRY(_start)

SECTIONS
{
  . = 0;

  .mac68k.code : ALIGN(2)
  {
    __mac68k_code_start = .;
    KEEP(*(.mac68k.start))
    *(.text .text.*)
    *(.rodata .rodata.*)
    *(.const .const.*)
    __mac68k_code_end = .;
  }

  /*
   * The bootstrap ABI deliberately has no A5 global-data world.  Collect every
   * construct that would need one and fail the link instead of producing a
   * subtly non-relocatable CODE resource.
   */
  .mac68k.unsupported (NOLOAD) : ALIGN(2)
  {
    *(.data .data.*)
    *(.sdata .sdata.*)
    *(.bss .bss.*)
    *(.sbss .sbss.*)
    *(COMMON)
    *(.got .got.* .got.plt)
    *(.plt .plt.* .iplt .iplt.*)
    *(.data.rel.ro .data.rel.ro.*)
    *(.init_array .init_array.*)
    *(.fini_array .fini_array.*)
    *(.preinit_array .preinit_array.*)
    *(.tdata .tdata.*)
    *(.tbss .tbss.*)
  }

  /DISCARD/ :
  {
    *(.comment)
    *(.note .note.*)
    *(.eh_frame .eh_frame_hdr)
    *(.gcc_except_table .gcc_except_table.*)
    *(.llvm_addrsig)
    *(.debug .debug_*)
  }

  __mac68k_code_size = SIZEOF(.mac68k.code);

  ASSERT(DEFINED(_start), "classic Mac bootstrap is missing _start")
  ASSERT(SIZEOF(.mac68k.unsupported) == 0,
         "classic Mac bootstrap does not yet support writable globals, TLS, constructors, or PLT/GOT sections")
  ASSERT(SIZEOF(.mac68k.code) > 0,
         "classic Mac bootstrap produced an empty CODE segment")
  ASSERT(SIZEOF(.mac68k.code) + 4 <= 0x8000,
         "classic Mac near-model CODE 1 exceeds 32768 bytes including its segment header")
}
