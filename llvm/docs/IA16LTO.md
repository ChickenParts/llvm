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
LTO backend. When invoking `ld.lld` directly, pass the CPU and TLS backend
options yourself:

```sh
"$LLVM_ROOT/bin/ld.lld" -m elf_ia16 -r -plugin-opt=mcpu=8086 \
  -plugin-opt=-emulated-tls -o plain.o plain.bc
```

Without `-plugin-opt=-emulated-tls`, direct LLD invocation uses the target's
native TLS model; IA16 cannot lower that model for an LTO `thread_local` global.

### Pinned Preen consumer check for
[ChickenParts/llvm#238](https://github.com/ChickenParts/llvm/issues/238)

The pinned upstream Preen source at `eeb2243eee6556311d17677d0fbe95ffda595892`
defines `static _Thread_local char error_message[256]` in `src/preen.c`
(SHA-256 `12af886f95085af1a641084015629cd6af110fddca9c9d3d2b235c267bbeb980`).
Its locked ordinary build uses `-femulated-tls`, `-march=8086`, and the small
memory model without `-flto`; the probe added `-flto` to that unit's existing
consumer flags.

With the consumer-lock-matched Clang/LLD handoff `7c0a6c568bd6` and DOS
runtime handoff `b850f444af6b`, both Clang-driven and direct LLD relocatable
LTO links succeeded when emulated TLS was enabled. The Clang driver invocation
used the pinned unit's consumer flags plus `-flto -fuse-ld=lld -nostdlib
-Wl,--oformat,elf32-i386 -Wl,-r`; its `-###` output included
`-plugin-opt=mcpu=8086` and `-plugin-opt=-emulated-tls`. The direct command was:

```sh
ld.lld -m elf_ia16 -r -plugin-opt=mcpu=8086 \
  -plugin-opt=-emulated-tls preen-lto.bc -o preen-direct.o
```

`llvm-readobj` and `llvm-objdump` on both outputs show the
`__emutls_v.error_message` descriptor and relocations to
`__emutls_get_address`. Omitting `-plugin-opt=-emulated-tls` from the direct
link still aborts selecting native TLS with `X86ISD::Wrapper
TargetGlobalTLSAddress` (SIGABRT). For an inspectable Clang-driver relocatable
output, pass `-Wl,--oformat,elf32-i386 -Wl,-r`; the DOS driver otherwise
selects MZ output. The maintained driver regression is
`clang/test/Driver/ia16/emulated-tls-lto.c`.

This verifies relocatable LTO lowering and option forwarding. It does not
establish a final DOS/MZ LTO executable. The small-model MZ link rejects this
TLS LTO case and a no-TLS LTO control with its `segelf` guard; the no-TLS
control also fails with the previous LLD. This pre-existing full-image limit
is tracked separately in
[ChickenParts/llvm#243](https://github.com/ChickenParts/llvm/issues/243).

The bitcode, lowered objects, command records, and object inspection logs from
this consumer check are retained under
`/mnt/build/llvm/issue238-validation-20261024/preen/`.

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
