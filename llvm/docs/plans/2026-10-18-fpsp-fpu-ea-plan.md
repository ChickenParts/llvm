# FPSP scalar FPU effective-address coverage

Continue #190 from the unchanged-source checkpoint: 36 streams preprocess,
2 objects assemble and 614 ordinary operand diagnostics remain. Locore #188 is
closed; preserve its successful native assembly and original-source identity.

- [ ] Capture failing native/control examples using the published compiler.
- [ ] Luna xhigh arithmetic implementation owns M68kInstrArithmetic.td/tests:
  add MC-only S/D/X memory-source FADD/FSUB/FMUL/FDIV and FCMP forms using
  existing EA encoders, plus 32-bit single-format immediate arithmetic needed
  by original FPSP. Preserve rounding opmodes and existing Dn/FP/immediate forms.
- [ ] Luna xhigh transfer implementation owns M68kInstrData.td/tests: fill
  missing scalar FMOVE memory EA/format combinations used by FPSP, prioritizing
  X indirect/indexed/absolute and S/D absolute loads/stores. Keep additions
  MC-only and avoid duplicate records for existing patterns.
- [ ] Neither task edits original NeXT files, staged inputs or generated text.
  No semantic shims, output rewriting, opcode injection or diagnostic masking.
  Preserve FPU predicates, legal EA direction/format restrictions and existing
  code-generation policy. Diagnose parser failures separately from missing MC
  records; packed formats and FMOVEM remain separate unless explicitly scoped.
- [ ] Root builds the existing feature compiler/tools incrementally with Ninja,
  runs all M68k MC tests and independently verifies bytes/fixups. Retry original
  FPSP/locore targets sequentially; verify source/generator/output identities.
- [ ] Independent review and resolve findings; commit/push each fix immediately,
  integrate by rebase, incrementally update the shared compiler and verify
  shared MC/reference checks and maintained runtime targets.
- [ ] Publish measured object/error counts, native scope and remaining gates
  in checked-in acceptance documentation and #190/#97. No paid model runs or
  new compiler build directories are needed.
