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

Pass `--stack16` to build the CPL3 client as IA-16 with CS.D=0/SS.B=0.
This path checks the full captured ESP on launch and after each normal
INT31 return, with upper half `a5c3`. The provider uses a ring-0 B=0 alias
spanning its return stack window. It still verifies register and carry
edits, stack guards and the DOS batch sentinel. Pass `--bochs` to run the
same guest on the strict Bochs i386 CPU model instead of QEMU.

Pass `--exception` for a CPL3 CS.D=0/SS.B=1 client at IOPL 0. It runs
actual CLI and STI (#GP 0), then loads a non-present DPL3 selector
(#NP 0x60). The C gate verifies the error, adjusts the return EIP, tests
GPR/CF edits and original SS:ESP, and checks DOS recovery. This mode also
supports `--bochs`.

Pass `--mixed-debug` for strict Bochs i386 qualification of a single vector-1
gate using real provider execute breakpoints and a data watchpoint, followed
by a CPL3 single-step trap. The guest verifies normal returns, the TF clear,
continued breakpoint arming and DOS recovery.

Combine `--exception --stack16` to exercise the alias-backed error return.
Use `--wrong-error` with the exception profile as a negative control.

Pass `--chain` for the protected default chain fixture, or
`--chain --stack16` for its 16-bit counterpart. A minimal provider answers
INT31 0204h queries for 00h, 7Fh, 80h and FFh. The client far-calls those
addresses using real PUSHF/CALL frames and verifies returned GPR and carry
values. The query and chain gateway both enter through the provider's
compiler-generated table. The complete CHKDPMI policy has its own consumer
tests.

Pass `--vector-table` to install entries from the provider table for
software INTs 00h, 7Fh, 80h and FFh, and for the hardware timer IRQ. The
client checks register and carry edits and waits for two actual timer
interrupts. The provider checks the interrupted state, acknowledges both
IRQs, masks IRQ0 after the second, and restores the original PIC mask on
return to DOS. The second IRQ verifies that the first EOI reached the PIC. Use
`--stack16` for the alias-backed return and `--bochs` for strict i386.
Use `--vector-table --mixed-stack` to install one alias-backed table and
keep it active while the client switches SS from B=1 to B=0 and back to B=1.
The guest checks each saved selector and the upper ESP sentinel in the B=0
calls, as well as the usual register, carry and DOS recovery checks.

Pass `--far-return` to call `[[clang::x86_far_return32]]` from a CPL3, IOPL 0
client using two real same-privilege 32-bit `LCALL`s. The caller tests AL=0
and AL=1 and checks all GPRs, EFLAGS, segment selectors, the returned CS:EIP
continuation marker and exact ESP restoration before the existing INT 31h and
DOS batch-recovery checks. This profile supports QEMU and `--bochs`.

Pass `--far-handler --opt-level=O0|O2|Oz` to enter a nonempty
`[[clang::x86_far_handler32]]` function at CPL3/IOPL0 through IRETD. The
provider builds the exact 8-byte EIP:CS frame at the top of the client's SS
stack, with a DPMI register image immediately above it. Client DS and SS have
different bases; the handler and its ordinary near helper use an explicit
`address_space(258)` pointer for the SS-relative image. The helper edits the
image. A test-only assembly continuation records the exact LRETL destination,
ESP, frame words, callee-saved GPRs, segment selectors and stack canaries. It
then calls an ordinary C verifier, which also performs a genuine CPL3 LCALL to
the same handler and checks its returned frame. Caller-saved registers and
arithmetic flags are deliberately unconstrained. Each optimization choice is
compiled separately; use QEMU and `--bochs` for guest qualification.

Pass `--resume-ac=ENABLEAM.COM` to verify AC resume on Bochs i486. Provide
a DOS setup program that sets CR0.AM and returns normally. The fixture runs
it before entering protected mode. Run once with `--stack16` and once with
the default 32-bit stack. The C client faults twice on a misaligned word
load. The first edited continuation retains AC and the second clears it,
letting the load and the DOS recovery complete. The provider checks the
interrupted ESP, the zero error code and sanitized privilege flags.

Pass `--segment-access` to check the protected-mode provider's DS, ES and SS
reads with a separate SS selector. It writes byte, word and dword values
through another selector with a
different base. The provider verifies the resulting bytes, adjacent
canaries, and restoration of its original ES before the ordinary CPL3 and
DOS return checks. Run with QEMU and with `--bochs`.

Pass `--exact-alloca` to run an ordinary i386 interrupt handler twice at
CPL0. It checks 5-byte fixed and 11- and 13-byte dynamic stack adjustments
and writes to each reserved region before the normal DOS recovery.
