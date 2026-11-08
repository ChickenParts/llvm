# IA16 stack protector execution test

Run `ruby run.rb TOOLCHAIN_BIN EMPTY_OUTPUT_DIR` with Ninja, NASM, and
`qemu-system-i386` installed. The runner builds two 8086 floppy guests and waits
for each to exit through QEMU's debug-exit device. Both guests use DS=0x1000
and SS=0x2000, and provide their own `__stack_chk_guard` and non-returning
`__stack_chk_fail`.

The first guest requires the protected function to return its argument without
calling the failure routine. The second overwrites the saved guard through SS
in the helper and requires the failure routine to run. The helper targets the
small-model O1 frame's SS:BP-2 slot; changing that frame layout requires updating
the fixture and checking the generated code. The test is not a guard entropy
provider and is not a replacement runtime.
