# IA16 full-register real-mode far procedure call

The C-only DOS COM guest calls a runtime far procedure through
`__ia16_farcall32_on_stack`. It checks an ordered four-word argument image,
then repeats with a null pointer and zero arguments. Both target calls are
ordinary C functions compiled with the far function attribute and return with
the compiler-generated RETF.

The fixture paragraph-aligns the far code section in the COM image. Its far
function pointer carries that section paragraph relative to the DOS load CS, so
the caller adds the runtime CS when it constructs the target segment. The test
therefore enters the C procedure through a distinct CS and returns with a real
far RETF.

The headless QEMU/GDB oracle records the complete target-entry register and
segment image, checks that the only visible return frame is IP:CS at `SP-4`,
and injects distinct output GPRs, data segments, and FLAGS at the target's RETF
instruction. The guest installs a C-only private-stack debug handler: it checks
the single-step frame first names the return stub's first instruction, then
checks the next frame advances by one byte (the staged PUSHF) before clearing
TF. This verifies the continuation captures the live flags before cleanup. The
guest checks the copied result, caller SS:SP/DS/ES, IF restoration, DF clearing,
stack guards, and batch-file continuation.

Run all three optimization levels with a built Clang/LLD and a DOS boot image:

```sh
ruby llvm/utils/ia16/realmode-farcall32-runtime/run.rb --opt=O0 \
  TOOLCHAIN_ROOT DOS_BOOT_IMAGE NEW_OUTPUT_DIRECTORY
ruby llvm/utils/ia16/realmode-farcall32-runtime/run.rb --opt=O2 \
  TOOLCHAIN_ROOT DOS_BOOT_IMAGE NEW_OUTPUT_DIRECTORY
ruby llvm/utils/ia16/realmode-farcall32-runtime/run.rb --opt=Oz \
  TOOLCHAIN_ROOT DOS_BOOT_IMAGE NEW_OUTPUT_DIRECTORY
```

Each run creates a fresh output directory, builds through Ninja, hashes the
compiler, resource header, fixture inputs, and disk image, and records the
headless QEMU command and guest markers in `receipt.json`. QEMU exits only
after the guest explicitly returns to the batch file and writes its exit code.

The C procedure's input FLAGS are normalized to
`((flags & 0x0fd5) | 2) & 0xfcff`: arithmetic flags and DF are preserved, bit 1
is set, and IF/TF are clear. This is the compiler interface's entry policy;
DPMI 0.9 function 0301h does not impose the same IF/TF clearing rule as
0300h/0302h. The DOS caller owns interrupt, debug, and NMI policy while the
monitor stack is suspended.

## Protected-mode far-call probe

Build `protected-farcall.c` for `ia16-pc-msdos` using `-march=i386`,
`-mmemory-model=tiny`, `-ffreestanding` and `-mgeneral-regs-only`. Link it
with the same `runtime.ld` and run it before the DOS sentinel program. It
reports `PM_FARCALL_PASS` after returning to real mode. The three calls cover
a B=0 stack with high ESP bits, a low B=1 stack with arguments and locals,
and a B=1 stack above 64 KB with a no-argument leaf.

With QEMU interrupt logging enabled, each call produces three software
INT 30h events. Check that the caller events bracket the target and have
identical SS:ESP. The target events report SS `0028h`, `0030h` and
`0040h` with upper ESP halves `A5C3h`, `0000h` and `0001h`
respectively. The C probe checks the argument words, both incoming IF
states, register and segment results, and canaries on all three stacks.
