# DOS32 real-mode bridge

`<dos32/bridge.h>` exposes the native i386 DOS32 DPMI bridge. It is not a
DJGPP ABI and is unavailable on other targets. All functions except the port
operations return zero on success, or -1 and set `errno` on failure. Invalid
arguments set `EINVAL`; DPMI failures set `EIO`, except allocation failure,
which sets `ENOMEM`. A successful interrupt only means the DPMI host ran it:
the real-mode result, including carry, is in the returned register image.

Initialize the entire 50-byte `dos32_rm_regs` image to zero, supply input
registers and real-mode segment values, and call `dos32_rm_interrupt`. The
reserved, SS and SP fields must be zero: the host supplies the real-mode stack
and no caller stack words are copied. On DPMI failure the input image is left
unchanged. Interrupt services may have their own failure convention or effects.
Callbacks are not provided: use polling. A future callback API must define
locked code, data and stack, lifetime, register preservation and interrupt
context restrictions.

`dos32_dos_alloc` rounds a nonzero size up to 16-byte paragraphs and returns a
real-mode segment and DPMI selector in a `dos32_dos_memory`. The selector is an
allocation handle, not a C pointer. Pass the intact block to `dos32_dos_free`;
success clears it. Its segment and any pointers into the allocation become
invalid on free. Allocations belong to the process and are not shared across
exec. On allocation failure the output block is unchanged.

`dos32_conventional_read` and `dos32_conventional_write` copy between ordinary
protected-mode buffers and an address in the first 1 MB of real-mode linear
address space. Convert a real-mode segment:offset as `(segment << 4) + offset`;
it is not a protected-mode C pointer. The complete range must fit below
`0x100000`; zero-sized copies are allowed at the endpoint. The runtime creates
and releases a DPMI selector for each copy. Caller is responsible for ensuring
that the addressed memory or device exists, is accessible, and is safe to read
or write. A descriptor cannot detect unmapped hardware or device side effects.
Video memory copy results depend on the active video mode and VGA registers.

`dos32_in8` and `dos32_out8` execute byte I/O instructions directly. The host
must permit the requested port; these functions cannot safely detect denied I/O
and may cause a protection fault, device side effects, or host-specific behavior.
They do not grant I/O permission. Qualified tests currently cover the VGA
sequencer index port with CWSDPMI r5 on QEMU; hardware and other DPMI hosts
require separate qualification.

`bridge_probe.c` exercises the interface with an installed INT 33h driver,
VGA, MS-DOS 6.22 and CWSDPMI r5. It tests INT 10h and its returned font pointer,
allocation/copy/free, rejected arguments, saved/restored text framebuffer bytes,
VGA index port read/write, and INT 33h reset/query. It requires an installed
mouse driver (CHKMOUSE `/TEST` suffices); it does not test physical mouse input.

Run the installed-SDK probe and headless guest with:

```
ruby llvm/utils/dos32/native/run-bridge.rb CLANG RESOURCE BOOT CWSDPMI CHKMOUSE DOSMARK GUEST_RUNNER NEW_OUTPUT
```

The runner uses Ninja, records the guest's input hashes, and verifies the owned
QEMU process has exited. Supply a real DOS boot image, CWSDPMI, CHKMOUSE and the
ChickenDOS `msdos_guest.rb` runner. It does not change a shared installation.
