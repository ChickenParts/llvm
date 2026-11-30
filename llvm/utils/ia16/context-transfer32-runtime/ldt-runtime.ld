OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .text : { monitor.o(.start) monitor.o(.text*) }
  .data : { monitor.o(.rodata*) monitor.o(.data*) monitor.o(.bss*) }
  monitor_stack_top = monitor_stack + 2032;
  monitor_resume_offset = monitor_resume;
  monitor_fail_offset = monitor_fail;
  . = ALIGN(16) + 0x10000;
  .client : AT(ADDR(.client) - 0x10000) {
    client.o(.text*) client.o(.rodata*) client.o(.data*) client.o(.bss*)
  }
  client_entry_low = client_entry - 0x10000;
  client_handler_low = client_handler - 0x10000;
  ldt_probe_low = ldt_probe - 0x10000;
  ldt_result_low = ldt_result - 0x10000;
  ldt_stack_low = ldt_stack - 0x10000;
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
