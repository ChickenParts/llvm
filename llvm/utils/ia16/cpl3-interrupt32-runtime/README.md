# TSS-backed ring-3 INT 31h guest

Run `ruby run.rb TOOLCHAIN DOS_FLOPPY NEW_OUTPUT` with a candidate build and
a bootable floppy image. The runner copies the floppy, builds two COM files
with Ninja, and boots headless QEMU. It records the tool hashes and guest
trace.

The monitor enters protected mode and installs a 32-bit TSS. The provider
loads and reads back TR before launching a CPL3 client at IOPL 0. The client
makes two actual INT 31h calls to a DPL3 gate. The provider verifies the saved
client selectors and stack, handles the calls on the TSS-selected stack, and
edits a general register and carry. The client verifies the results and uses
a third INT 31h call to request a CPL3 callback. The callback uses IRETD to
reach the no-frame thunk. The provider checks that the fourth INT 31h entry
came from that thunk with the original callback registers, DF and CF, and
exact post-IRETD ESP. The monitor checks both stack guards,
returns to DOS, and requires a subsequent batch command to run.
