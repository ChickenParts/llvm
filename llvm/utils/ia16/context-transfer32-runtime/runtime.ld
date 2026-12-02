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
  .client : AT(ADDR(.client) - 0x10000) { client.o(.text*) client.o(.rodata*) client.o(.data*) client.o(.bss*) }
  client_entry_low = client_entry - 0x10000;
  client_handler_low = DEFINED(client_handler) ? client_handler - 0x10000 : 0;
  control_bad_low = DEFINED(control_bad) ? control_bad - 0x10000 : 0;
  control_visits_low = DEFINED(control_visits) ? control_visits - 0x10000 : 0;
  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
}
