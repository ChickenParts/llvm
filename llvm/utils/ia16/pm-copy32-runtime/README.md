# IA-16 protected-mode copy with 32-bit offsets

Run with Clang, LLD, llvm-objcopy, NASM, Ninja, Ruby and either QEMU or Bochs.

```sh
ruby run.rb /path/to/toolchain /path/to/new-qemu-output qemu
ruby run.rb /path/to/toolchain /path/to/new-bochs-output bochs
```

The C23 copy fixture runs with 32 MB of guest RAM. It checks overlapping
and identical ranges in both copy directions with alignment variations
and lengths from 0 through 19, then tests 32 KB transfers across a 64 KB
offset boundary and between two distinct windows above 16 MB that share
the same low offset bits. The assembly harness only boots the probe and
provides an independent fault oracle. No inline assembly is used by the
copy translation unit.

The oracle tries 100 KB offsets through DS and ES before and after the
copy, with independent #GP recovery. The strict i386 Bochs guest requires
both restored selector caches to reject those accesses. The QEMU guest
compares against the initial behavior of its TCG CPU. The probe also
checks the original DS, ES, FS, and GS selectors, unchanged SP, clear IF/DF
and real-mode recovery.
Both guests run an `-O0` and an `-Oz -flto` image.
