/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */

ENTRY(_start)
SECTIONS {
  /* The loader uses segment-relative offsets. Give it a disjoint VMA
     and place it first on disk. The DPMI image is addressed from zero. */
  .dos32.loader 0x80000000 : AT(0) { KEEP(*(.text.dos32.loader)) }
  __dos32_prefix_size = SIZEOF(.dos32.loader);
  .dos32.header 0 : AT(__dos32_prefix_size) { KEEP(*(.dos32.header)) }
  .text : AT(__dos32_prefix_size + ADDR(.text)) {
    __dos32_text_start = .;
    KEEP(*(.text._start))
    *(.text .text.*)
    __dos32_text_end = .;
  }
  .rodata : AT(__dos32_prefix_size + ADDR(.rodata)) {
    *(.rodata .rodata.* .gcc_except_table .gcc_except_table.*)
  }
  .eh_frame_hdr : AT(__dos32_prefix_size + ADDR(.eh_frame_hdr)) {
    HIDDEN(__eh_frame_hdr_start = .);
    *(.eh_frame_hdr)
    HIDDEN(__eh_frame_hdr_end = .);
  }
  .eh_frame : AT(__dos32_prefix_size + ADDR(.eh_frame)) {
    HIDDEN(__eh_frame_start = .);
    KEEP(*(.eh_frame))
    HIDDEN(__eh_frame_end = .);
  }
  .preinit_array : AT(__dos32_prefix_size + ADDR(.preinit_array)) {
    HIDDEN(__preinit_array_start = .);
    KEEP(*(.preinit_array .preinit_array.*))
    HIDDEN(__preinit_array_end = .);
  }
  .init_array : AT(__dos32_prefix_size + ADDR(.init_array)) {
    HIDDEN(__init_array_start = .);
    KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*)))
    KEEP(*(.init_array))
    HIDDEN(__init_array_end = .);
  }
  .fini_array : AT(__dos32_prefix_size + ADDR(.fini_array)) {
    HIDDEN(__fini_array_start = .);
    KEEP(*(SORT_BY_INIT_PRIORITY(.fini_array.*)))
    KEEP(*(.fini_array))
    HIDDEN(__fini_array_end = .);
  }
  .data : AT(__dos32_prefix_size + ADDR(.data)) {
    *(.data .data.* .got .got.plt)
    /* Materialize the final alignment padding even in a no-CRT link. */
    BYTE(0)
  }
  __dos32_payload_size = ADDR(.data) + SIZEOF(.data);
  PROVIDE(__dos32_mmap_size = 0x1000000);
  .bss : {
    *(.bss .bss.* COMMON)
    __llvm_libc_dos_mmap_page_state = .;
    . += DEFINED(__llvm_libc_dos_mmap_arena) ? __dos32_mmap_size / 4096 : 0;
  }
  _end = ALIGN(., 16);
  PROVIDE(__dos32_heap_size = 0x40000);
  PROVIDE(__dos32_stack_size = 0x10000);
  __llvm_libc_heap_limit = _end + __dos32_heap_size;
  __dos32_stack_top = ALIGN(__llvm_libc_heap_limit + __dos32_stack_size, 0x1000);
  .dos32.mmap __dos32_stack_top (NOLOAD) : {
    KEEP(*(.dos32.mmap))
    . = __dos32_stack_top +
        (DEFINED(__llvm_libc_dos_mmap_arena) ? MAX(1, __dos32_mmap_size) : 0);
  }
  __dos32_image_end = __dos32_stack_top + SIZEOF(.dos32.mmap);
  ASSERT(!DEFINED(__llvm_libc_dos_mmap_arena) ||
         (__dos32_mmap_size > 0 && __dos32_mmap_size < 0x80000000 &&
          (__dos32_mmap_size % 4096) == 0), "invalid DOS32 mmap size")
  ASSERT(__dos32_heap_size > 0 && __dos32_heap_size < 0x80000000,
         "invalid DOS32 heap size")
  ASSERT(__dos32_stack_size > 0 && __dos32_stack_size < 0x80000000,
         "invalid DOS32 stack size")
  ASSERT(SIZEOF(.dos32.header) == 12, "expected a DOS32 payload header")
  ASSERT(__dos32_prefix_size > 0 && __dos32_prefix_size < 0x10000,
         "invalid DOS32 loader size")
  ASSERT(__dos32_image_end < 0x80000000, "DOS32 image is too large")
  /DISCARD/ : { *(.comment .note.GNU-stack) }
}
