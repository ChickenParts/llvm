/*
 * Single-segment classic 68K Macintosh runtime image.
 *
 * The ELF executable is linked at VMA zero and remains an inspectable
 * intermediate. llvm-mac68k-pack prepends a runtime header, records every
 * internal R_68K_32 relocation, and serializes the image as CODE 0/CODE 1.
 */
/* Output target selected by ld.lld -m m68kelf. */
OUTPUT_ARCH(m68k)
ENTRY(_start)

SECTIONS
{
  . = 0;

  .mac68k.image : ALIGN(2)
  {
    __mac68k_image_start = .;
    KEEP(*(.mac68k.start))
    *(.text .text.*)

    . = ALIGN(4);
    *(.rodata .rodata.*)
    *(.const .const.*)

    . = ALIGN(4);
    __mac68k_preinit_array_start = .;
    KEEP(*(.preinit_array .preinit_array.*))
    __mac68k_preinit_array_end = .;

    __mac68k_init_array_start = .;
    KEEP(*(.init_array .init_array.*))
    __mac68k_init_array_end = .;

    __mac68k_fini_array_start = .;
    KEEP(*(.fini_array .fini_array.*))
    __mac68k_fini_array_end = .;

    . = ALIGN(4);
    __mac68k_data_start = .;
    *(.data .data.*)
    *(.sdata .sdata.*)
    *(.data.rel.ro .data.rel.ro.*)
    __mac68k_data_end = .;

    . = ALIGN(4);
    __mac68k_bss_start = .;
    *(.bss .bss.*)
    *(.sbss .sbss.*)
    *(COMMON)
    __mac68k_bss_end = .;

    . = ALIGN(2);
    __mac68k_image_end = .;
  }

  /* These require ABI or loader machinery that the single-image runtime does
   * not yet implement. Fail the link instead of silently emitting a bad app. */
  .mac68k.unsupported (NOLOAD) : ALIGN(2)
  {
    *(.got .got.* .got.plt)
    *(.plt .plt.* .iplt .iplt.*)
    *(.tdata .tdata.*)
    *(.tbss .tbss.*)
    *(.ctors .ctors.*)
    *(.dtors .dtors.*)
  }

  /DISCARD/ :
  {
    *(.comment)
    *(.note .note.*)
    *(.eh_frame .eh_frame_hdr)
    *(.gcc_except_table .gcc_except_table.*)
    *(.jcr)
    *(.llvm_addrsig)
    *(.debug .debug_*)
  }

  __mac68k_image_size = SIZEOF(.mac68k.image);

  ASSERT(DEFINED(_start), "classic Mac runtime is missing _start")
  ASSERT(SIZEOF(.mac68k.unsupported) == 0,
         "classic Mac runtime does not support GOT/PLT, TLS, or legacy ctor sections")
  ASSERT(SIZEOF(.mac68k.image) > 0,
         "classic Mac runtime produced an empty image")
  ASSERT(SIZEOF(.mac68k.image) + 24 <= 0x8000,
         "classic Mac near-model image exceeds the minimum CODE 1 envelope")
}
