# IA-16 auxiliary carry ABI runtime

This fixture exercises the internal LLVM carry-result attributes before their
C pragma interface is enabled. NASM callers invoke nonleaf LLVM definitions
that return CF alone or AX plus CF, with both carry states and AX=0xffff.
LLVM callers invoke distinct assembly routines and check the returned values.
The test includes direct far entry and an indirect far assembly call, as well as
near calls in each of the five memory models. It checks an exact AX clobber with
BX preserved in both call directions. It also calls a far-data-pointer
definition with a distinct ES, checks the advanced offset and preserved ES,
and exercises an ES clobber and a volatile stack local in that definition.
An exact contract with a CF result tests both carry states across ES restore.
An exact empty clobber set also tests an AX identity result.
No-argument exact-empty CF functions test both carry states while checking
distinct nonzero sentinels in every general-purpose register.
Deliberately corrupted assembly cases test the carry, AX and
exact-preservation observations.

Run an isolated candidate and save the artifacts under `/mnt/build/llvm/`:

```sh
ruby llvm/utils/ia16/aux-carry-runtime/run.rb \
  /mnt/build/llvm/path/to/llc /mnt/build/llvm/aux-carry-check
```

Ninja builds 8086-targeted objects with machine verification at O0, O1, and O2.
QEMU runs them with a 486 CPU model, as QEMU does not provide an 8086 model.
The payload runs from one shared code/data/stack segment, so it does not prove
that separately placed data or stacks work. Native, full LTO and ThinLTO C
coverage depends on the C interface and remains separate from this fixture.
