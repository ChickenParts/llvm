# IA16 OMF inputs with ELF LTO linking

The IA16 ELF linker accepts native OMF objects alongside full-LTO or ThinLTO
bitcode produced for `ia16-pc-none-omf`. LTO preserves the module's target,
8086 CPU selection, and segmented-pointer data layout. Its generated OMF
objects enter the same OMF input path used for ordinary native objects;
the final `elf_ia16` link produces ELF.

For example, with the shared toolchain:

```sh
LLVM_ROOT=/mnt/build/llvm/metachicken-llvm
"$LLVM_ROOT/bin/clang" --target=ia16-pc-none-omf -march=8086 \
  -std=gnu23 -ffreestanding -flto -c plain.c -o plain.bc
"$LLVM_ROOT/bin/ld.lld" -m elf_ia16 --entry=entry -o plain.elf plain.bc
```

Use `-flto=thin` for ThinLTO. Existing native OMF or ELF inputs and linker
scripts can be supplied to the link normally. Runtime libraries remain the
consumer's responsibility for direct `ld.lld` invocation; obtain the shared
toolchain's builtins path as described in [SharedBuild.md](SharedBuild.md).

### Emulated TLS

For IA16 bitcode compiled with `-femulated-tls`, keep that option on a
Clang-driven LTO link. The DOS linker forwards the selected TLS model to LLD's
LTO backend. When invoking `ld.lld` directly, pass the backend option yourself:

```sh
"$LLVM_ROOT/bin/ld.lld" -m elf_ia16 -plugin-opt=-emulated-tls \
  -o plain.elf plain.bc
```

Without the option, direct LLD invocation uses the target's native TLS model;
IA16 cannot lower that model for an LTO `thread_local` global.

Interrupt bitcode retains the explicit `byref` frame argument in address
space 2 through `llvm-dis`, `llvm-as`, and LTO. The historical x86 interrupt
bitcode upgrade still applies to old functions without explicit `byref` or
`byval` argument attributes.

## Acceptance scope

The #71/#72 validation combined a plain C call with an interrupt handler that
clears carry in its saved frame. Full and ThinLTO at `-O0`, `-O2`, and `-Oz`,
each linked with NASM OMF and ELF objects, passed QEMU runtime checks for
registers, stack balance, foreign DS/SS, and saved FLAGS. This is 12 runtime
configurations; execution on QEMU's 486 CPU alone is not proof that every
instruction is 8086-compatible. The linker regression additionally checks
8086 code generation for the reduced function.

The original ChickenDOS mixed bitcode/NASM kernel inputs also linked with
the original resident/BSS/stack bounds enforced. That link check does not
claim a complete ChickenDOS LTO boot acceptance run.
