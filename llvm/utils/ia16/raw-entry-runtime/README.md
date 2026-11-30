# Raw-entry execution fixture

Run with a compiler containing the raw-entry contract:

```sh
python3 llvm/utils/ia16/raw-entry-runtime/run.py --build /path/to/build --out /path/to/new-results
python3 llvm/utils/ia16/raw-entry-runtime/run.py --build /path/to/build --out /path/to/new-negative-results --negative-control
python3 llvm/utils/ia16/raw-entry-runtime/run.py --build /path/to/build --out /path/to/new-linker-results --linker-segments --optimization Oz --memory-model small --enable-if 0 --stack-pointer 0x10
```

The default 24 lanes cover O0/O2/Oz, tiny/small, IF disabled/enabled after
setup, and ordinary/wrapped incoming stack offsets. A boot-sector loader
transfers through a foreign far jump with seeded registers and FLAGS.
The C entry copies its by-value snapshot before calling a normal C helper.
GDB captures all fourteen words, the linker-owned scratch image, the body
segments/stack and IF/DF state, and six boundary canaries. The negative
control deliberately decrements the observed SP; that mismatch alone must
be detected. The named-segment lane exercises explicit SEGELF companions.

The fixture masks the PIC. It does not test asynchronous IRQ/NMI entry,
nested entries, physical 8086 reserved FLAGS, or complete DOS applications.
Snapshot FLAGS comparisons use the writable 8086 bits and fixed bit 1.
QEMU is a real-mode execution oracle, not an 8086 instruction-floor oracle;
compiler and assembler tests provide the latter checks.

Each output directory must be new. Commands, logs, captured registers, input
hashes, and a manifest are retained. QEMU uses the writable lane directory
for temporary snapshot files. GDB and QEMU startup have bounded timeouts.

The independent lane-selector checks run without a compiler or emulator:

```sh
python3 llvm/utils/ia16/raw-entry-runtime/test_lanes.py llvm/utils/ia16/raw-entry-runtime/lanes.py
python3 llvm/utils/ia16/raw-entry-runtime/run.py --list-lanes
```

## Local stack allocation after FLAGS capture

The focused regression for issue #65 uses a Ruby/Ninja runner and guest exit
signals. It imposes no program timeouts and needs no debugger:

```sh
ruby llvm/utils/ia16/raw-entry-runtime/local-stack.rb \
  /mnt/build/llvm/metachicken-llvm /mnt/build/llvm/issue65-results
```

The output directory must be new. Eight positive lanes cover O0/Oz,
tiny/small models, IF disabled/enabled, and ordinary/wrapped incoming SP.
They allocate and use a volatile local array, check all incoming snapshot
fields (including FLAGS), verify body segments and IF/DF, and check scratch
and stack boundary canaries. A ninth lane deliberately expects the wrong
incoming carry flag and must fail. QEMU exits 33 for success and 35 for that
negative control. Logs, image hashes, and results are retained in the output.
The compiler and assembler target the 8086; QEMU supplies the execution oracle.

## Compact no-capture entry

The focused no-capture acceptance exercises both BIOS CS:IP forms, verifies
that the previous stack canaries survive, checks new SS:SP and DS:ES, tests
DF/IF policies, and runs a C local plus a helper call on the new stack. The
NASM sources provide a synthetic BIOS loader, far-jump harness, and test-only
register-state observer called as an ordinary C helper; the raw entry under
test is compiled from C. It uses Ruby, Ninja, NASM, and headless QEMU; each
owned guest is recorded and checked against the host process list after exit.
The separate
`llvm/test/tools/llvm-ia16-boot/compact-entry.test` check builds a minimal
FAT12 VBR and enforces its 448-byte code budget.

```sh
ruby llvm/utils/ia16/raw-entry-runtime/no-capture.rb \
  /path/to/llvm-build /path/to/new-results
```
