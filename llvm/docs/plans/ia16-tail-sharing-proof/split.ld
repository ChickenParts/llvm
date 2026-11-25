ENTRY(a)
SECTIONS {
 .text 0 : AT(0) { *(.text.kernel.core.a) *(.text.kernel.core.b) }
 .other 0 : AT(0x10000) { *(.text.kernel.core.tail) }
}
