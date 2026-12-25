# Owned i386 interrupt runtime acceptance

This fixture qualifies the C-only `clang::x86_owned_interrupt32` entry on a
headless 486 guest. It builds a 16-bit DOS monitor, a separate 32-bit client,
and two attributed provider gates. All guest code is C; the runner rejects
inline assembly in the emitted LLVM IR.

Run one optimization lane per fresh output directory:

```sh
ruby llvm/utils/ia16/owned-interrupt32-runtime/run.rb --opt=O0 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-interrupt32-runtime/run.rb --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-interrupt32-runtime/run.rb --opt=Oz TOOLCHAIN DOS_IMAGE NEW_OUTPUT
ruby llvm/utils/ia16/owned-interrupt32-runtime/run.rb --negative --opt=O2 TOOLCHAIN DOS_IMAGE NEW_OUTPUT
```

`TOOLCHAIN` is the Clang/LLD installation containing headers identical to this
source tree. `DOS_IMAGE` is a bootable DOS floppy image; the runner copies it
before installing the probe and completion program. Each output directory must
be new. The runner builds with Ninja and requires Ruby, mtools, GDB, QEMU, and
`llvm-objdump` alongside Clang and LLD. QEMU runs with `-display none`; GDB
captures provider register state through a local QEMU socket.

The monitor creates distinct client and provider descriptors. The client uses
different nonflat DS and SS bases, with FS selecting its data base and GS its
stack base. The C client keeps the `x86_intcall32` register image in global data
so the intrinsic's pointer is addressed through client DS; its C stack uses an
aliased offset through client SS. The provider uses separate CS and data/stack
segments, with DS, ES, and SS bases compatible for ordinary C access.

The positive lane makes four real INT31 calls across two entries. It checks
all seven returned GPRs, arithmetic flag edits, IF/DF preservation, the saved
client selectors and stack, and ignored edits to structural state. QEMU's
interrupt log verifies the client selector values and segment bases. A GDB
oracle stops in provider C for each call and checks provider CS/DS/ES/SS,
null FS/GS, and ESP within the owned stack. Provider globals and stack guards
are checked by the monitor after the gate exits.

The client then issues INT21 with AX=4C01. The terminal provider gate transfers
to the 16-bit monitor, which restores DOS state and terminates the COM program;
the next AUTOEXEC program emits the batch completion sentinel. The negative
lane changes one expected client register result and requires the monitor to
reject it after the same interrupt, provider-state, and guard checks.

`receipt.json`, `provider-oracle.log`, `provider-observations.json`, the QEMU
interrupt trace, generated Ninja file, linker map, and guest image are retained
in each output directory. This qualifies same-CPL ring-0 execution on QEMU's
486 model with the supplied DOS image; it does not qualify privilege changes,
virtual-8086 mode, asynchronous nesting, or physical hardware.
Pass `--far-entry` to also test the owned protected far-call entry. GDB
places a 32-bit LCALL at a reserved executable site before the client runs.
Four calls cover both AL values with each IF state. The provider validates
the read-only snapshot and the debugger checks the RETF continuation,
registers, selectors, original frame, and a canary immediately below its
36-byte scratch range. The original interrupt and DOS recovery checks
run afterward.

Pass `--far-entry-cs-relative` to exercise
`[[clang::x86_owned_far_entry32_cs_relative(stack_top, 8, 16)]]` using
a single entry and alternating provider GDT triplets. The two constants
are positive multiples of eight, at most 65528, and denote byte offsets
from the actual entered CS selector. The caller must provide valid ring-0
GDT data and writable B=1 stack selectors at those offsets without
16-bit wraparound. Both selector bases must agree with the linked code
image base. The same offset may designate both data and stack.

The rest of the owned far-entry ABI is identical: a 60-byte read-only
snapshot, 36 bytes of client scratch below the eight-byte LCALL frame,
exclusive provider stack, null provider FS/GS, IF/DF masked inside C,
and genuine RETF with the original caller state. The caller must keep
TF clear and ensure safe interrupt/NMI behavior as in the absolute variant.

The CS-relative lane compiles the client and provider for i386 and checks
four real LCALLs across both descriptor triplets and both IF states. The
debugger observes the actual provider CS/DS/ES/SS before ordinary C work,
distinct client data and stack bases, separate DS/ES memory canaries, and
the untouched client return frame and scratch-floor canary.
