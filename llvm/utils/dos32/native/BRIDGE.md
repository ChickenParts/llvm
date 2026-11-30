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
The managed INT 33h callback interface below provides event delivery.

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

## Managed INT 33h callback

`dos32_mouse_callback_install(handler, context, extra_data, extra_size, mask)`
allocates one DPMI 0303h real-mode RETF callback and exchanges it with INT 33h
function 0014h. Only one may be active per process. The handler receives the
mutable `dos32_rm_regs` image and the supplied context; segment fields in the
image are real-mode values. The runtime advances the real-mode return frame
before calling the handler and returns to the DPMI host with IRETD. Editing
CS, IP, SS or SP changes control flow and is the caller's responsibility.
`dos32_mouse_callback_address` reports its real-mode segment and offset for
inspection. Registration and removal must use the managed operations: do not
register the returned address separately or retain it after removal.

The runtime locks the entire statically linked image, including all linked
text, read-only data, globals, callback state, trampoline, register image and
an 8 KB private callback stack. This may fail for large programs or hosts with
limited lockable memory; installation reports `ENOMEM` and does not fall back
to unlocked operation. The handler must point inside the linked text. A
non-null `extra_data` and `extra_size` additionally lock one caller-owned range
(e.g. heap context); the context pointer must be inside the static image or
that range. The native loader must provide readable CS and writable DS with
the same base, as the standard DOS32 loader does. The caller must keep any extra range allocated and must ensure
that every byte and every transitive code/data reference used by the handler is
within the locked image or that range. The runtime cannot infer arbitrary
pointers reached by C code. Overlapping DPMI locks are balanced independently.

DPMI enters the trampoline on its locked host stack with virtual interrupts
disabled. The runtime saves that stack, selects its own flat, 16-byte-aligned
stack, calls the C handler, checks the boundary guards, restores the host
stack and registers and returns. The caller must keep handler stack usage below
4 KB, including its callees, and must not enable interrupts or allow nested
callback entry (including NMI reentry). The DPMI register image is shared and
cannot safely be reentered. Do not call DOS, DPMI, libc, the thread scheduler,
allocation, blocking operations or callback lifecycle functions from the
handler. Avoid TLS, floating-point and SIMD state; compile the handler and its helpers
with `-mgeneral-regs-only`. The wrapper does not save FPU/SIMD state. All code and data reached by any permitted helper must be
locked, and helpers must obey the same interrupt restrictions. The callback
runs asynchronously relative to foreground C; use volatile state and the
virtual-interrupt critical section below to exchange queue data.

`dos32_interrupt_disable()` returns the prior virtual-interrupt state (0 or 1)
and disables delivery; `dos32_interrupt_restore(previous)` restores that
state. These use DPMI 0900h/0901h, not the physical FLAGS IF bit. Pass only a
returned state to restore, and keep the protected critical section short. The
callback lifecycle operations preserve the caller's prior virtual state on all
ordinary success and error paths. They are foreground-only and must not be
called concurrently by separate threads.

`dos32_mouse_callback_remove()` exchanges the previous INT 33h callback back
and frees the DPMI address only if the driver reports that this runtime's
address was displaced. If another callback owns the vector, removal restores
that owner's registration and fails with `EBUSY`, keeping the callback and all
locks live. A later retry is permitted once the other owner has relinquished
all references and restored this callback. If exchange or rollback cannot
prove ownership, the runtime keeps the allocation and locks, and may return
`EIO` or `EBUSY`; an ambiguous initial exchange cannot safely be detached by
this API. If DPMI free or unlock fails after confirmed detachment, call remove
again to retry cleanup. Stack-guard damage is reported as `EOVERFLOW` after
successful detachment. A failed install can still leave a callback allocation
or locks live: call remove and do not terminate the process or release the
extra data until cleanup succeeds. If removal reports uncertain ownership,
external resolution is required; process exit while an address can still be
called is unsafe. Cooperation from other INT 33h clients is required: once an
owner gives up its registration, it must not retain a hidden reference to this
callback.

The callback test needs a real DPMI host and CHKMOUSE `/PS2`, not `/TEST`.
The QMP runner compiles an ordinary C client, sends movement, press, drag and
release in order without draining the queue, forces queue overflow and resync,
and tests ownership displacement/refusal, renewed event delivery and cleanup.
The runtime's white-box C probe also reserves unused real DPMI callback slots
to force host allocation failure and verify rollback and retry. It checks a
heap-backed locked context, a real host lock request, VIF restoration and the
private stack's available headroom. CWSDPMI r5 accepted the out-of-range lock
request, so that guest does not qualify the host lock-failure path. QEMU PS/2 and CWSDPMI are separate from
physical-device and other-host qualification.

```
ruby llvm/utils/dos32/native/run-mouse-callback.rb CLANG RESOURCE BOOT CWSDPMI CHKMOUSE DOSMARK NEW_OUTPUT
```
