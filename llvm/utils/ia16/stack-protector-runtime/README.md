# IA16 stack protector execution test

Run `ruby run.rb TOOLCHAIN_BIN EMPTY_OUTPUT_DIR` with Ninja, NASM, and
`qemu-system-i386` installed. The runner builds 8086 floppy guests and waits
for each to exit through QEMU's debug-exit device. All guests use DS=0x1000
and SS=0x2000, and provide their own `__stack_chk_guard` and non-returning
`__stack_chk_fail`.

For each of the five memory models, a good guest requires the protected function
to return its argument without calling the failure routine; a low-word guest
corrupts the saved guard through SS and requires failure. The compact and large
models also have high-word corruption guests, testing the full 32-bit guard.
The C fixture uses a volatile stack local and a no-argument callback; it does
not pass an SS address as a near DS pointer. The corruption helper targets the
O1 frame's saved-guard offset: SS:BP-4 for near data and SS:BP-10/-8 for far
data. Changing that frame layout requires
updating the fixture and checking the generated code. The test is not a guard
entropy provider and is not a replacement runtime.
