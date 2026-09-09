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
