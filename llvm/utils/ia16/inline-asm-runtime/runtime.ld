__ia16_selector_.text = 0x1000;
__ia16_offset_origin_.text = 0;
__ia16_selector_.farobject = 0x2000;
__ia16_offset_origin_.farobject = 0;
__ia16_selector_.data = 0x4000;
__ia16_offset_origin_.data = 0;
__ia16_selector_.bss = 0x4000;
__ia16_offset_origin_.bss = 0;
SECTIONS {
 .text 0 : { *(.text .text.*) }
 .farobject 0x3000 : { *(.farobject) }
 .data 0x4000 : { __pool_start = .; *(.data .data.*) }
 .bss 0x5000 : { *(.bss .bss.* COMMON) }
 /DISCARD/ : { *(.eh_frame .eh_frame.*) }
}
