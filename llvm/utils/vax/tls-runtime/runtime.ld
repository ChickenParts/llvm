/* SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception */
ENTRY(_start)
SECTIONS {
 . = 0x1000;
 .text : { *(.text*) }
 .data : { *(.data*) }
 . = 0x3004;
 .tdata : { *(.tdata.first) *(.tdata.second) }
 .tbss : { *(.tbss.zero) *(.tbss.padding) *(.tbss.distant) }
 /DISCARD/ : { *(.comment) *(.note*) *(.eh_frame*) }
}
