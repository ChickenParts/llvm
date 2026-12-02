# Owned i386 interrupt resume-flag acceptance

Builds assembly-free C with Ninja and copies a bootable DOS floppy. Supply
Clang, its matching installed resource headers, and LLD in TOOLCHAIN.

```sh
ruby run.rb TOOLCHAIN DOS_FLOPPY NEW_QEMU_OUTPUT
ruby run.rb --hardware-only TOOLCHAIN DOS_FLOPPY NEW_BOCHS_OUTPUT
```

The headless QEMU run uses GDB to check three hardware EFLAGS frames before
and after the provider return code. They cover the RF opt-in, the unmarked
handler, and preserving an existing RF bit after C clears the staged bit.

The headless Bochs run uses the i386 CPU model without a debugger. A real
DR0 instruction breakpoint hits twice, with one instruction execution per
call and the slot still enabled. A data-write watchpoint then hits once.
The monitor checks the three exception counts, register results, stack
guards, and a separate DOS batch completion marker. The two lanes are
separate because QEMU's GDB stub intercepts the guest debug exception.

Each run records a receipt and its input hashes. The Bochs lane defaults to
the BIOS files under `/usr/share/bochs`, and accepts `BOCHS_BIN` and
`BOCHS_SHARE` for other installations.
