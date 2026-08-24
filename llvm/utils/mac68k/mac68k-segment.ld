/*
 * Pure-code near-model extension segment for classic 68K Macintosh.
 *
 * The linked ELF is a host-side intermediate. llvm-mac68k-segment extracts
 * .mac68k.segment and stores it after the four-byte Segment Manager header of
 * a CODE resource. All retained references must be PC-relative and resolve
 * within this segment; writable data and absolute addressing are forbidden.
 */
OUTPUT_FORMAT("elf32-m68k")
OUTPUT_ARCH(m68k)
ENTRY(__mac68k_segment_start)

SECTIONS
{
  . = 0;

  .mac68k.segment : ALIGN(2)
  {
    __mac68k_segment_start = .;
    *(.text .text.*)
    . = ALIGN(2);
    *(.rodata .rodata.*)
    *(.const .const.*)
    . = ALIGN(2);
    __mac68k_segment_end = .;
  }

  .mac68k.unsupported (NOLOAD) : ALIGN(2)
  {
    *(.data .data.*)
    *(.sdata .sdata.*)
    *(.bss .bss.*)
    *(.sbss .sbss.*)
    *(COMMON)
    *(.data.rel.ro .data.rel.ro.*)
    *(.preinit_array .preinit_array.*)
    *(.init_array .init_array.*)
    *(.fini_array .fini_array.*)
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

  ASSERT(SIZEOF(.mac68k.segment) > 0,
         "classic Mac extension segment produced no code")
  ASSERT(SIZEOF(.mac68k.unsupported) == 0,
         "classic Mac extension segments cannot contain writable data, TLS, constructors, or GOT/PLT state")
  ASSERT(SIZEOF(.mac68k.segment) + 4 <= 0x8000,
         "classic Mac extension segment exceeds the near-model CODE envelope")
}
