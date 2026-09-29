# Compact IA16 INT-call execution checks

```sh
QEMU_I386=/path/to/qemu-system-i386 ruby run.rb /path/to/toolchain /mnt/build/llvm/intcall-check
```

The runner uses maintained Ninja targets and runs without a program timeout.
Each of O0/O2/Oz exercises eight calls: the scalar AX/BX interface and the
existing frame interface with discarded, used, and escaping outputs, each
with IF clear and set. A mock BIOS verifies AX/BX, verifies the old frame's
other zero-valued inputs, clobbers every exposed GPR including BP and DS/ES,
and returns CF and DF set. Checks verify callee-saved registers, SS/SP, DS/ES,
IF flow, cleared live DF, and the complete used/escaping output snapshots.
SS differs from DS throughout; the scalar and local-frame cases also use a
foreign DS. Hardware IRQs are masked to isolate the deliberately enabled IF
case from unrelated firmware activity.

The mock BIOS obeys the documented SS:SP/IRET contract. The test executes
8086-targeted code on QEMU's 486 model; execution alone is not an instruction
set audit. CodeGen tests check the generated 8086 sequences separately.

Use `--baseline` as the third argument to replace the scalar call with the
old full-frame interface, allowing the same harness to validate old tools.
The result JSON, assembly, compiler stack-usage files, build logs, image and
QEMU command are retained in the output directory. Compiler stack-usage
reports do not account for pushes hidden in inline assembly or firmware.

Additional compact-only lanes use both a translation-unit `-march=i386` and
an `arch=i386` function attribute within an 8086 translation unit. At each
optimization level the BIOS corrupts all seven full-width GPRs; the caller
checks EBX/ESI/EDI/EBP upper halves as well as their low halves and the segment,
stack and FLAGS properties above. These do not change the legacy full-frame
API's 16-bit contract. There are nine passing configurations in a full run;
`--baseline` runs only the three 8086 configurations.

The fixture does not claim IRQ-atomicity during restoration after IRET;
maskable IRQs are disabled at the PIC while testing IF propagation.
