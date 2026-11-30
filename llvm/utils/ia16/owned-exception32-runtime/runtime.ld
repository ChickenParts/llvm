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
  client_ss_landing_ok_low = client_ss_landing_ok - 0xf000;
  client_redirect_low = client_redirect_landing - 0x10000;
  client_ss_landing_low = client_ss_landing - 0x10000;
  client_ss_transfer_low = client_ss_transfer - 0x10000;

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
  gp_gate_low = owned_gp - 0x10000;
  ss_gate_low = owned_ss - 0x10000;
  prepare_ss_gate_low = owned_prepare_ss - 0x10000;
  int21_gate_low = owned_int21 - 0x10000;
  provider_probe_low = provider_probe - 0x10000;
  provider_stack_top = provider_stack + 2032;
  provider_stack_low = provider_stack - 0x10000;
  provider_stack_top_low = provider_stack_top - 0x10000;
  provider_gdt_low = provider_gdt - 0x10000;
  provider_ldt_low = provider_ldt - 0x10000;
  provider_hits_low = provider_hits - 0x10000;
  provider_bad_low = provider_bad - 0x10000;
  provider_exception_hits_low = provider_exception_hits - 0x10000;
  provider_exception_bad_low = provider_exception_bad - 0x10000;
  provider_exception_codes_low = provider_exception_codes - 0x10000;
  provider_exception_eips_low = provider_exception_eips - 0x10000;
  provider_exception_return_eips_low = provider_exception_return_eips - 0x10000;
  provider_exception_esps_low = provider_exception_esps - 0x10000;
  provider_exception_sses_low = provider_exception_sses - 0x10000;
  provider_redirect_flags_low = provider_redirect_flags - 0x10000;
  provider_stack_offsets_low = provider_stack_offsets - 0x10000;
  provider_stack_values_low = provider_stack_values - 0x10000;
  provider_cookie_low = provider_cookie - 0x10000;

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
