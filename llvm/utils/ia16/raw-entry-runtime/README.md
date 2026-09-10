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
