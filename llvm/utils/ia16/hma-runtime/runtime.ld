__ia16_selector_.text = 0xffff;
__ia16_offset_origin_.text = 0;
__ia16_selector_.vectors = 0x2000;
__ia16_offset_origin_.vectors = 0;
__ia16_selector_.result = 0x2000;
__ia16_offset_origin_.result = 0;
__ia16_selector_.mode = 0x2000;
__ia16_offset_origin_.mode = 0;
__ia16_selector_.oldvec = 0x2000;
__ia16_offset_origin_.oldvec = 0;
__ia16_selector_.progress = 0x2000;
__ia16_offset_origin_.progress = 0;
__ia16_selector_.data = 0x2000;
__ia16_offset_origin_.data = 0;
__ia16_selector_.bss = 0x2000;
__ia16_offset_origin_.bss = 0;
"low_segment!" = 0x20000;
bottom = 0x3000;
top = 0x3800;
scratch = 0x3a00;
SECTIONS {
 .text 0x10 : { *(.text .text.*) *(.fartext .fartext.*) }
 .vectors 0x2000 : { *(.vectors) }
 .result 0x2010 : { *(.result) }
 .mode 0x2014 : { *(.mode) }
 .oldvec 0x2018 : { *(.oldvec) }
 .progress 0x201c : { *(.progress) }
 .data 0x2020 : { *(.data .data.*) }
 .bss 0x2200 : { *(.bss .bss.* COMMON) }
 /DISCARD/ : { *(.eh_frame .eh_frame.*) }
}
