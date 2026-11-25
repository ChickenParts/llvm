# Compact IA16 INT-call execution checks

```sh
QEMU_I386=/path/to/qemu-system-i386 ruby run.rb /path/to/toolchain /mnt/build/llvm/intcall-check
```

The default run covers tiny, small, medium, compact, and large memory models.
Set `IA16_MODELS` to a space-separated subset to select specific models. The
fixture functions use near code pointers in every model; compact and large
pass the escaping register frame as a far data pointer.

The runner uses maintained Ninja targets and runs without a program timeout.
Each of O0/O2/Oz exercises fourteen calls: the scalar AX/BX interface, the
compact AX+FLAGS interface with both carry results, and the existing frame
interface with discarded, used, and escaping outputs, each with IF clear and
set, plus a near-stack frame segment-preservation probe for each IF state. A
mock BIOS verifies AX/BX, verifies the old frame's other zero-valued inputs,
returns distinct AX values with CF clear and set, and clobbers every exposed
GPR including BP and DS/ES. Checks verify returned AX and CF/DF, callee-saved
registers, SS/SP, DS, IF flow, cleared live DF, and the complete used/escaping
output snapshots. A near-stack frame probe snapshots DS/ES immediately around
`__ia16_intcall` to check its segment-preservation contract. Far-data models
skip the ambient ES check across C function calls because ordinary far-data
accesses use ES as a scratch segment. SS differs from DS throughout; the
scalar and local-frame cases also use a foreign DS. Hardware IRQs are masked
to isolate the deliberately enabled IF case from unrelated firmware activity.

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
API's 16-bit contract. The default matrix has 45 passing configurations (three
architecture lanes, five memory models, and three optimization levels).
`--baseline` replaces the scalar call with the old full-frame interface and
runs the five memory models at all three optimization levels. `IA16_MODELS`
can reduce either matrix for focused runs.

The fixture does not claim IRQ-atomicity during restoration after IRET;
maskable IRQs are disabled at the PIC while testing IF propagation.

The raw payload is linked at VMA zero and loaded at `1000:0000`, while the
fixture deliberately runs with `DS=3000`. Its link script does not relocate a
C data segment, so register images use explicit field stores instead of static
aggregate initializers that would require far accesses to constant data.
