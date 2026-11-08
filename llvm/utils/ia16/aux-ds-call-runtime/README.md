# IA-16 auxiliary DS call runtime

This LLVM-level fixture calls an assembly routine with a far data argument in
DS:SI and captures its DS:BX result. The assembly changes DS before returning;
the caller checks the result, its original DS, and a global before and after
the call. The guest runs with CS, resident DS, and SS in three distinct
segments. Assembly also calls LLVM definitions that receive DS:SI, preserve
an additional AX argument during resident DS setup, access the global, return
an integer or CF, and restore the incoming DS. Each model has a separate linked
image. DS:BX result definitions are exercised with both an explicit DS
clobber and an exact contract that preserves the incoming segment. Near-data
lanes initialize
2000:8000 (physical 0x28000); far-data lanes initialize 0800:0000 (physical
0x08000). The linker script places the far segment marker and the object at
the same paragraph-aligned linked address. The runner audits these addresses
for every image, and initializes only the representation used by that lane.

Run against an isolated candidate under `/mnt/build/llvm/`:

```sh
ruby llvm/utils/ia16/aux-ds-call-runtime/run.rb \
  /mnt/build/llvm/path/to/llc /mnt/build/llvm/aux-ds-call-check
```

To exercise the C pragma interface in both directions, use the matching
isolated Clang instead:

```sh
ruby llvm/utils/ia16/aux-ds-call-runtime/run-c.rb \
  /mnt/build/llvm/path/to/clang /mnt/build/llvm/aux-ds-c-check
```

For cross-translation-unit full and ThinLTO, supply the matching isolated
linker as well:

```sh
ruby llvm/utils/ia16/aux-ds-call-runtime/run-lto.rb \
  /mnt/build/llvm/path/to/clang /mnt/build/llvm/path/to/ld.lld \
  /mnt/build/llvm/aux-ds-lto-check
```

The C fixture also discards a `modify nomemory` result from an assembly
routine that writes an I/O port; its output confirms the call was retained.
Ninja builds 8086-targeted objects at O0, O1 and O2 with machine verification.
QEMU uses its 486 CPU model. The negative cases check the passed segment and
the caller's DS restoration, entry DS, entry AX, returned CF, and result
registers. Packed AX+CF results are checked in both C/assembly directions,
including AX=0xffff with both carry states. The LTO runner uses O2 and
verifies that calls between separate C translation units survive linking.
All C fixture functions explicitly use near code addresses.
