OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .monitor : {
    monitor.o(.start)
    monitor.o(.text* .rodata* .data* .bss*)
  }
  .monitor_stack 0x4000 : AT(0x4000) {
    monitor.o(.monitor_stack)
  }
  .monitor_idt 0x4800 : AT(0x4800) {
    monitor.o(.monitor_idt)
  }
  monitor_stack_top = monitor_stack + 1008;
  monitor_resume_offset = monitor_resume;

  .client (DEFINED(stack16) ? 0x1000 : 0x10000) : AT(0x1000) {
    client.o(.client.entry)
    client.o(.text* .rodata* .data* .bss*)
    stack_switch.o(.text* .data*)
    gate.o(.client_chain)
    *(.client.text* .client.rodata* .client.data* .client.bss*)
  }
  client_image_end = ADDR(.client) + SIZEOF(.client);
  .client_stack (DEFINED(stack16) ? 0x3000 : 0x12000) : AT(0x3000) { client.o(.client_stack) }
  client_callback_offset = DEFINED(client_callback) ? client_callback : 0;
  client_stack_provider_offset = client_stack + 0x1000;
  client_stack_low = client_stack - (DEFINED(stack16) ? 0 : 0xf000);
  client_stack_top_offset = client_stack - (DEFINED(stack16) ? 0 : 0x1000) + 1008;
  far_handler_iret_frame_offset = client_stack_top_offset - 512;
  far_handler_lcall_stack_offset = client_stack_top_offset - 512;
  far_handler_resume_stack_offset = client_stack_top_offset - 64;
  far_handler_guard_offset = client_stack_top_offset - 1004;
  client_result_low = client_result - (DEFINED(stack16) ? 0 : 0xf000);

  .provider 0x18000 : AT(0x8000) {
    gate.o(.text* .rodata* .data* .bss*)
  }
  provider_start_low = provider_start - 0x10000;
  provider_gate_low = DEFINED(provider_gate) ? provider_gate - 0x10000 : 0;
  provider_default_table_low = DEFINED(provider_default_table) ? provider_default_table - 0x10000 : 0;
  client_signal_provider_offset = DEFINED(client_irq_signal) ? client_irq_signal + (DEFINED(stack16) ? 0x10000 : 0x1000) : 0;
  provider_debug_low = DEFINED(provider_debug) ? provider_debug - 0x10000 : 0;
  provider_debug_base_low = DEFINED(provider_debug_base) ? provider_debug_base - 0x10000 : 0;
  provider_exception_low = DEFINED(provider_exception) ? provider_exception - 0x10000 : 0;
  provider_exact_alloca_low = DEFINED(provider_exact_alloca) ? provider_exact_alloca - 0x10000 : 0;
  provider_stack_low = provider_stack - 0x10000;
  provider_result_low = provider_result - 0x10000;
  provider_client_esps_low = provider_client_esps - 0x10000;
  launch_top_low = launch_stack + 1008 - 0x10000;
  interrupt_top_low = provider_stack + 2032 - 0x10000;

  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }
  ASSERT(_start == 0x100, "the COM must begin at the monitor entry")
  ASSERT(ADDR(.monitor) + SIZEOF(.monitor) <= 0x1000, "monitor overlaps client")
  ASSERT(ADDR(.client) + SIZEOF(.client) <= ADDR(.client_stack), "client overlaps stack")
  ASSERT(LOADADDR(.provider) + SIZEOF(.provider) < 0xf000, "oversized COM")
}
