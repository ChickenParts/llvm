# Original Mach FPSP complete assembly and relocatable link

Issue #190, 2026-10-18. Original mk-108.1 FPSP now builds **36/36 objects**
and its original-order `fpsp.o` through maintained Ninja targets, with **zero
operand diagnostics and zero assertions**. This completes assembly and
relocatable-link acceptance; runtime execution, full kernel linking and boot
remain separate gates under #97.

## Compiler changes

Native MC additions cover bounded ADDI/SUBI register forms, absolute ADD
sources/destinations, logical immediate absolute destinations and EORI memory,
displaced SUBQ.W, EXG, MOVEA spellings, integer-format FMOVE/FADD/FSUB,
FTST.X, indirect FABS.X and byte-immediate FCMP. The legacy FNEGX in-place
spelling duplicates the FP register into native source/destination fields.

Existing code-generation patterns and canonical decoders are preserved.
Overlapping assembler spellings are parser-only; genuinely new encodings have
native decoders. Immediate field checks, instruction extensions, reserved bits,
CPU/FPU gates and legal-EA rejection remain active. This is bounded coverage;
for example integer FMOVE brief PC-indexed source mode remains unsupported.

## Original consumer acceptance

`ninja -C /mnt/build/llvm/issue185-kernel-20261017 -k0 -j4 kernel-fpsp-relocatable`
completes all 36 objects and links the aggregate using the original manifest
order and `ld64.lld -arch m68k -r`. All 36 streams preprocess unchanged.
Inspection confirms an MC68040 Mach-O relocatable with nonempty text/data
sections and retained relocations. Its SHA256 is
`112d1dae153f2ccd96a27b01fd6c685f8cdee9ce7401ef1576dd388f4ab13d64`.

The original converter, 809 archived kernel inputs, 37 copied generated
outputs and execution receipts retain their qualified identities. No original
sources, staged/generated text, semantic shims or injected opcodes were used.
Locore remains byte-identical, SHA256
`3dd10f45933e3421897c9180de0ee5780d1c0c172f005a2ea6abd35b30f9e597`.

## Evidence and review

Luna xhigh agents implemented disjoint arithmetic, integer data and FPU
sections. Root independently reviewed the code, corrected overlapping decoder
and code-generation risks, and ran builds/tests. Independent cross-reviews
checked CPU, EA, width, decoder and memory-effect rules.

The independent Motorola PRM/GNU opcode oracle checks **28 encodings**, all
rejected by the baseline, plus object disassembly. Existing tests that treated
newly implemented legal operands as unsupported were replaced by positive
coverage; illegal operands and address/immediate overflow remain negative.

Evidence root: `/mnt/build/llvm/next-fpsp-final-forms-20261018/`, including
`BASELINE.json`, `baseline-forms.json`, `feature-ORACLE.json`,
`fpsp-qualified.log`, `aggregate-inspection.log`, `locore-qualified.log` and
`RESULT.json`. Previous checkpoint:
[NeXTSTEPFPSPOperandClosureAcceptance.md](NeXTSTEPFPSPOperandClosureAcceptance.md).

## Shared publication and regression results

Compiler commit `0cc10b376fac17676fef5a55c20f180f84831f8d` is pushed to
`metachicken`. The canonical shared source is at that revision and the existing
shared build updated incrementally in 68 Ninja steps without configuration
changes. Compiler SHA256:
`3c35c42e1fa7647ad15a50d6dcb2be6f29d2bd95b8d9817d614907feefeea372`.

Both feature and shared builds pass **477/477 tests** (352 MC and 125 M68k
code-generation tests), **28/28 independent encoding/disassembly probes**, and
**20/20 immediate policy checks**. Shared maintained IA16 and M68k builtins
targets complete. No test failure remains.

A small independent Ninja qualification under `shared-consumer/` first runs
the maintained original-source/output guards, then uses shared Clang to
preprocess and assemble every receipted stream and shared LLD to link the
36 objects in manifest order. Its aggregate and locore are byte-identical to
the maintained feature consumer. This adds cross-toolchain acceptance without
changing the maintained consumer configuration or any execution receipt.

See `lit-feature-final.log`, `lit-shared.log`, `shared-ORACLE.json`,
`shared-build.log`, `shared-builtins.log`, `shared-consumer.log` and
`shared-consumer-ninja.rb`. Immediate checks are retained in the preceding
operand-closure evidence root as `next-final-IMMEDIATE-RESULT.json` and
`shared-next-final-IMMEDIATE-RESULT.json`.
