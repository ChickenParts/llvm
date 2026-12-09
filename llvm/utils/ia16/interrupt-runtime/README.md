# IA16 C interrupt runtime regressions

These compiler-only assembly fixtures establish and check real interrupt state;
all code under test is C23. They cover mutable hardware frames, the saved-register
accessor, distinct DS/ES/SS, DF, locals, IRET chaining, caller IF preservation and
opaque SS pointers. The negative controls must fail with their expected reason.

Requires NASM, GNU ld with elf_i386 support, Python 3, GNU timeout and
qemu-system-i386, plus the built Clang and llvm-objcopy. Run in a copy to keep
images and logs outside the source checkout:

```sh
cp -a llvm/utils/ia16/interrupt-runtime "$EVIDENCE/runtime"
cd "$EVIDENCE/runtime"
export IA16_BIN="$LLVM_ROOT/bin"
for mode in control context-control intrchain-control c context intrchain intrchain-local intrchain-opaque; do
  ./run-runtime.sh "$mode" || exit
 done
python3 check-oracle.py
python3 check-chain-oracle.py
```

Default optimization levels are O0 and O2; `IA16_OPTS="0 2 z"` adds Oz.
QEMU exit 33 is success, other encoded exits identify failing invariants; timeout
is failure. Keep the generated assembly, ELF objects, raw images and result logs.
These focused regressions do not replace the existing release acceptance matrix.

### Resumable UD2 probe

Build `resumable-ud2.c` for `ia16-pc-msdos` with `-march=i386
-mmemory-model=tiny -ffreestanding -mgeneral-regs-only`. Link it as a COM
program with `ld.lld -m elf_ia16 --oformat=binary` and
`../owned-interrupt32-runtime/finish.ld`. Run it from a disposable DOS image
on a 386 or later. The probe installs an actual vector 6 handler, checks the
faulting bytes on each visit, advances IP by two, and checks that both
continuations execute with the original SP. It restores the old vector and
reports `UD2_PASS` on port E9h and zero on port F4h.

Build with `-DCHECK_EXACT_ALLOCA=1` to exercise byte-exact allocation while
handling each fault. The handler checks the actual SP after subtracting
5 bytes and then a variable odd count, with writes through SS-qualified
pointers in both allocated regions.
