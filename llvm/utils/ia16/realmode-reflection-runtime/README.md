# IA16 foreground real-mode interrupt reflection

The C-only COM test installs two temporary IVT entries, reads back the
selected entry at runtime, and invokes it on a supplied real-mode stack.
The two handlers check the exact hardware frame address and stack words,
test live IF/TF against the saved FLAGS, and edit the returned register
state and FLAGS. The monitor checks the full-width results, guard words,
and its own SS:SP, DS, ES, and IF. It restores the IVT and PIC masks before
returning to DOS with INT 21h. A second COM records batch continuation.

Run against a built Clang/LLD with their matching resource headers:

```sh
ruby llvm/utils/ia16/realmode-reflection-runtime/run.rb \
  TOOLCHAIN_ROOT DOS_BOOT_IMAGE NEW_OUTPUT_DIRECTORY
```

Use `--opt=O0`, `--opt=O2` (default), or `--opt=Oz` to select optimization.
Use `--negative` to require rejection of a deliberately wrong EBP result.
Use `--oracle` with host GDB to sample every full GPR and segment at entry
and change the seven upper GPR halves and FS/GS immediately before the
handler's real IRET. The guest verifies that those changes reach the
register image. This test keeps the handler and caller entirely in C.
The runner builds using Ninja, copies the DOS image, launches a headless
QEMU 486 guest, and records its exit status, artifact identity and ownership
in `receipt.json`. QEMU runs to the guest's explicit exit. The original
boot image is only read.
