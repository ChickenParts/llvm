# IA16 far call and pushed interrupt runtime

The strict C23 caller uses `__ia16_farcall` and `__ia16_intcall_push` with a
register image. The external NASM test fixture installs INT 60h, checks all
nine input registers and the exact word at `SS:SP+6` on interrupt entry,
returns distinct register and FLAGS values, and checks the caller's preserved
BX, SI, DI, BP, DS, ES, SS, SP, IF and cleared DF. The far handler returns by
RETF; the interrupt handler edits its hardware FLAGS image and returns by IRET.
An incorrect expected pushed word is the negative control.

Run with Clang, LLD, llvm-objcopy, NASM, Ninja and QEMU:

```sh
ruby llvm/utils/ia16/far-push-runtime/run.rb /path/to/toolchain /path/to/fresh-output
```

The runner compiles the caller as C23, without source assembly; it uses the
compiler's matching resource headers by default. `IA16_HEADERS` overrides
that directory for a private candidate. Pass `--native` as the final argument
to require the firmware intrinsic and reject any inline assembly in the emitted
LLVM IR. The baseline mode supports earlier compilers whose firmware lowering
uses inline assembly. Optional `IA16_CPUS`, `IA16_MODELS` and `IA16_OPTS`
select space-separated subsets of `8086 i386`, `tiny small` and `O0 O2 Oz`.

All guests run on QEMU's 486 model with `-display none` and no deadline. The
runner records the command, image hash, PID and reaping status; check the
host-visible process list separately if running inside a process namespace.
A positive guest exits 33; the negative control exits 67. This fixture does
not claim execution on physical 8086 or 386 hardware.
