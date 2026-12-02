OUTPUT_FORMAT(binary)
ENTRY(_start)
SECTIONS {
  . = 0x100;
  .monitor.text : {
    monitor.o(.start)
    monitor.o(.text*)
    monitor.o(.rodata*)
  }
  .monitor.data : {
    monitor.o(.data*)
    monitor.o(.bss*)
  }
  .monitor.stack 0x4000 : AT(0x4000) {
    monitor.o(.monitor_stack)
  }
  monitor_stack_top = monitor_stack + 2032;
  monitor_resume_offset = monitor_resume;

  . = 0x10000;
  .client : AT(0x1000) {
    client.o(.client.entry)
    client.o(.text*)
    client.o(.rodata*)
    client.o(.data*)
    client.o(.bss*)
  }
  client_entry_low = client_entry - 0x10000;
  client_release_low = client_release - 0xf000;
  client_result_low = client_result - 0xf000;
  client_code_base_low = client_code_base - 0xf000;
  client_data_base_low = client_data_base - 0xf000;

  . = 0x12000;
  .client_stack : AT(0x3000) {
    client.o(.client_stack)
  }
  client_stack_low = client_stack - 0xf000;

  . = 0x18000;
  .provider : AT(0x8000) {
    gate.o(.text*)
    gate.o(.rodata*)
    gate.o(.data*)
    gate.o(.bss*)
  }
  int31_gate_low = owned_int31 - 0x10000;
  int32_gate_low = owned_int32 - 0x10000;
  preserve_gate_low = owned_rf_preserve - 0x10000;
  debug_gate_low = owned_debug - 0x10000;
  int21_gate_low = owned_int21 - 0x10000;
  provider_probe_low = provider_probe - 0x10000;
  provider_stack_top = provider_stack + 2032;
  provider_stack_low = provider_stack - 0x10000;
  provider_stack_top_low = provider_stack_top - 0x10000;
  provider_cookie_low = provider_cookie - 0x10000;
  provider_hits_low = provider_hits - 0x10000;
  provider_bad_low = provider_bad - 0x10000;
  provider_int31_calls_low = provider_int31_calls - 0x10000;
  provider_int32_calls_low = provider_int32_calls - 0x10000;
  provider_preserve_calls_low = provider_preserve_calls - 0x10000;
  provider_debug_calls_low = provider_debug_calls - 0x10000;
  provider_execute_breaks_low = provider_execute_breaks - 0x10000;
  provider_data_breaks_low = provider_data_breaks - 0x10000;
  provider_far_hits_low = DEFINED(provider_far_hits) ? provider_far_hits - 0x10000 : 0;
  provider_live_flags_low = provider_live_flags - 0x10000;
  provider_stack_offsets_low = provider_stack_offsets - 0x10000;
  provider_stack_values_low = provider_stack_values - 0x10000;

  /DISCARD/ : { *(.eh_frame*) *(.comment*) *(.note*) }

  ASSERT(LOADADDR(.monitor.data) + SIZEOF(.monitor.data) <= 0x1000,
         "monitor data overlaps the client image")
  ASSERT(ADDR(.monitor.stack) + SIZEOF(.monitor.stack) == 0x4800,
         "unexpected monitor stack size")
  ASSERT(ADDR(.monitor.data) + SIZEOF(.monitor.data) < 0x10000,
         "16-bit monitor exceeded its segment")
  ASSERT(ADDR(.client) + SIZEOF(.client) <= 0x12000,
         "client text/data overlaps its stack")
  ASSERT(ADDR(.client_stack) + SIZEOF(.client_stack) <= 0x18000,
         "client stack overlaps provider image")
  ASSERT(SIZEOF(.client_stack) == 1024, "unexpected client stack size")
  ASSERT(ADDR(.provider) + SIZEOF(.provider) <= 0x20000,
         "provider image exceeds its 32-bit segment")
  ASSERT(LOADADDR(.provider) + SIZEOF(.provider) < 0xf000,
         "COM image exceeds the conventional 64 KB segment")
}
