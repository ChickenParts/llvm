# IA16 IRQ table runtime probe

The probe installs three IVT entries. It triggers the first and last in 8086
code with distinct register, segment, CF and DF sentinels, then waits for
physical PIC IRQ0 to enter the middle slot. The dispatcher invokes a real
IRET handler on a distinct SS and verifies its register image and stack
offset. The oracle checks the pool's 18-byte write boundary and the interrupted
registers after both software entries return.

In a build directory, define absolute paths for `source` (this directory),
`clang`, and `lld` in `build.ninja`, set `opt = -Oz`, then add
`include $source/build.ninja`. Build with `ninja`. Run the resulting probe
against a DOS boot floppy.

```sh
IA16_GUEST_BASE=/path/to/dos-boot.img ruby /path/to/irq-table-runtime/run.rb qemu ISSUE431.COM
IA16_GUEST_BASE=/path/to/dos-boot.img ruby /path/to/irq-table-runtime/run.rb bochs ISSUE431.COM
```
