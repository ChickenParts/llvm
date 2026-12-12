IA16 386 mode transition
========================

``<ia16intrin.h>`` defines ``ia16_descriptor_table_t``, the packed six-byte
386 operand containing a 16-bit limit and a 32-bit linear base. ``__ia16_sgdt``,
``__ia16_sidt``, ``__ia16_lgdt`` and ``__ia16_lidt`` transfer the entire 32-bit
base; ``__ia16_read_cr0`` reads CR0. All are compiler memory barriers. These
operations require an i386 or later and privilege to execute the instructions.

``__ia16_read_msw()`` uses the 16-bit form of SMSW on 286 and later in any
IA-16 memory model. It reads the machine status word (CR0[15:0] on 386 and
later) without changing the processor state. Bit 0 (PE) is clear in
real-address mode and set in protected mode, including virtual-8086 mode.
On processors with user-mode instruction prevention, a privileged monitor
must keep CR4.UMIP clear if an unprivileged client is to execute SMSW directly.

``__ia16_read_mode_segments`` captures CS, DS, ES and SS. The paired
``__ia16_enter_protected_mode`` and ``__ia16_leave_protected_mode`` operations
accept ``ia16_mode_segments_t``. Each changes only CR0.PE, immediately far
jumps to the same offset in the supplied CS, then loads DS, ES and SS. The
operation keeps SP unchanged; arithmetic flags and EAX are clobbered. It is a
compiler memory barrier. Interrupts are not enabled or restored by it.
``__ia16_read_stack_pointer`` reports the current SP, for checking stack
continuity at comparable points in a function.

The caller must arrange every condition below before entering the sequence:

* Run natively at real mode or protected ring 0, on a 386 or later with paging
  off; enter only when PE is clear and leave only when PE is set.
* Clear IF and TF and quiesce NMI and other asynchronous events during each
  transition. A protected-mode window can enable NMI after the caller
  installs a suitable protected IDT and validates its handler and stack.
  Quiesce NMI again before leaving and keep it masked until the original
  real-mode IDTR and segments are restored. The caller owns interrupt
  controller, NMI and exception policy.
* Use tiny or small model with 16-bit stack and code. Protected-mode CS, DS,
  ES and SS descriptors must be present ring-0 descriptors with 16-bit defaults,
  byte granularity, 64KB limits, and bases equal to the physical bases of the
  corresponding real-mode segment registers. CS must be readable executable,
  DS/ES/SS writable data; CS must contain the code continuation and SS must
  contain the current frame, stack and all interrupt/fault scratch needed by
  the caller. All descriptor accessed bits must already be set or the GDT must
  be writable. FS and GS must not be used until independently made valid.
  The table intrinsics take generic near pointers, which address through DS;
  as with other near-data C code, generic pointers to stack objects require
  DS and SS to have the same base. The compiler's private transition frame is
  explicitly SS-relative.
* Install the GDT before entering, keep it valid throughout protected mode, and
  provide matching real-mode CS, DS, ES and SS values when leaving. Preserve
  the old GDTR/IDTR and restore them before re-enabling events. Segment
  mappings must stay equivalent across the entire switch, including the
  compiler's SS-local temporary frame and all code/data accessed by C.
* Provide an appropriate protected IDT if any exception or NMI can occur.
  The caller owns A20, address reachability, stack capacity, and any device or
  platform state. This interface does not implement DPMI or paging.

The C23-only disposable guest regression checks two round trips, CR0, segment
registers, SP, GDTR, IDTR, restored IF and a DOS INT 21h call. It includes an
incorrect-visit-count negative control. The FreeDOS/QEMU 486 qualification
passes at ``-O0`` and ``-Oz``, with assembly-free LLVM IR. See
``llvm/utils/ia16/mode-switch-runtime/README.md`` for the runner.

Protected-mode copying
----------------------

``__ia16_pm_memmove32(dst_selector, dst_offset, src_selector, src_offset,
count, backward)`` copies a 32-bit byte count between 32-bit offsets in
the two supplied protected-mode segments. A nonzero direction byte
copies from high addresses to low addresses. The caller chooses the
direction from the ranges' linear addresses when they overlap, including
when distinct selectors name overlapping ranges.

Use the intrinsic on 386 or later in the tiny or small memory model, at
protected CPL0 with a 16-bit stack and IF and TF clear. The caller provides
readable source and writable destination descriptors, and ranges that fit
within the 32-bit offset space. The original DS and ES must remain
reloadable with equivalent descriptor contents until the operation finishes. The caller
owns interrupt, NMI and fault policy.

The compiler prepares the arguments before borrowing DS and ES. It can
pass them directly in registers when it can prove that the temporary
argument record is private to the call. It restores
both selectors before returning, leaves FS and GS untouched, and clears DF
while preserving the caller's other flags. It performs no stack accesses
while the copy selectors are installed and acts as a compiler memory
barrier.

Live segment access
-------------------

On a 386 or later, ``__builtin_ia16_read_fs()`` and
``__builtin_ia16_read_gs()`` read the visible selectors.
``__builtin_ia16_write_fs(selector)`` and
``__builtin_ia16_write_gs(selector)`` reload the selected register, including
its descriptor cache, subject to the processor's normal rules.

``__builtin_ia16_seg_load8(segment, offset)`` and its ``16`` and ``32``
variants perform a single byte, word or dword access through the named
live segment. The matching ``__builtin_ia16_seg_store8(segment, offset, value)``
family writes that width. Use the constants ``__IA16_SEG_DS``,
``__IA16_SEG_ES``, ``__IA16_SEG_FS``, ``__IA16_SEG_GS`` or
``__IA16_SEG_SS`` from ``<ia16intrin.h>`` for the first argument.
The offset is an ``unsigned long``. Addresses use the 386 address-size
override even for offsets below 64 KB, so the CPU applies the live
descriptor's base, limit and permissions to the whole access.

These builtins are ordered with respect to memory and other segment
operations. A memory access preserves the live segment registers, flags and
general-purpose registers used internally, and needs eight bytes of
additional writable stack space for two saved dword registers. A target
access that faults follows the caller's fault policy.
