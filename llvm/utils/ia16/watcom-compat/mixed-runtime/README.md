# Mixed Open Watcom/LLVM real-mode acceptance

This fixture links real Open Watcom 16-bit OMF code and LLVM IA-16 ELF code
into one bare-metal real-mode image. Each compiler produces both callers and
callees. No Watcom implementation source or runtime library is copied.

```sh
IA16_BIN=/path/to/llvm/bin \
IA16_LLD=/path/to/ia16-capable/ld.lld \
WATCOM=/path/to/watcom \
RUNS=/path/to/output \
ruby llvm/utils/ia16/watcom-compat/mixed-runtime/run.rb
```

The host needs Ruby, NASM, GNU objcopy, and qemu-system-i386. `QEMU_BIN` can
select another QEMU executable. LLVM must include the IA-16 backend and OMF
linker input support. The script uses Watcom `binl64/wcc`, small model, 8086
instructions, and disables stack probes because this image has no DOS runtime.
QEMU exits through the debug-exit device; the script sets no program timeout.

The 113 checks cover LLVM O0/O1/O2 against Watcom `-od` and `-ox`:

- Both directions of 16-bit integer BX, BX/CX and DX-return calls.
- Both directions of caller-pop and routine-pop stack arguments.
- Both directions of nonvariadic 32-bit `__watcall` arguments: the mixed
  scalar/pair case uses the free BX:CX pair and reuses the DX scalar hole; the
  pair-exhaustion case sends the long and all later arguments to the stack.
- Both directions of unaliased explicit-WatCall functions, cross-referenced C
  data, and unaliased register `#pragma aux` functions verify the measured
  function and data spellings against real WCC symbols.
- Both directions of unaliased two-argument `__cdecl` and `__stdcall` calls
  verify the leading-underscore names and calling conventions against real
  WCC objects. Four negative controls corrupt either compiler's result for
  each convention; the runtime must catch each mismatch.
- Both directions of a small-model `__far` data pointer passed after one
  16-bit scalar, dereferenced against distinct LLVM and WCC data objects. Two
  negative controls corrupt the pointer-call result in either compiler.
- A WCC caller keeps its third scalar live in DX across an LLVM callee with the
  same scalar-plus-far-pointer signature. This positive check runs in all six
  optimization pairs. WCC `-od` spills the live value around the call; WCC
  `-ox` relies on DX preservation, so a deliberate assembly clobber control
  runs for LLVM O0/O1/O2 with WCC `-ox`.
- SI/DI/BP preservation and final SP balance around the mixed call sequence.
- A live LLVM SI value across a real Watcom callee declared `modify [si]`.
- DX/CX sentinels across multiplication and AX sentinels across DX-result calls,
  in both compiler directions.
- Deliberate incorrect-result, corrupted-register and unbalanced-stack controls.
- Deliberate 32-bit pair corruption in either compiler's callee must fail.
- At O2, removing the LLVM caller's SI-clobber annotation must fail the live-SI
  check. The deliberate unused-DX clobber must also fail the WCC live-value
  check. These controls verify execution, not just IR text.

Expected QEMU exits are 33 for positive runs, 67 for value failures (including
the explicit-calling-convention and far-pointer controls, the unused-DX
clobber and missing SI annotation), 69 for register corruption and 71 for
stack imbalance.
`results.json`, command logs and compiler/linker/WCC SHA-256 identities are
written under `RUNS`. This measures the tested small-model integer subset;
it does not establish DOS startup, runtime-library compatibility, arbitrary
register groups, all memory models, C++ ABI parity, or physical 8086 execution.

The initial 26-run fixture passed but did not test DX/CX preservation across
multiplication. Adding those sentinels made the old compiler fail its positive
run. The 28-run version also checks the preservation attribute with a deliberate
negative control. Acceptance uses Open Watcom 2.0 beta WCC built January 7,
2025; exact compiler/linker identities are recorded for each run. Clang's PCH
regression separately checks alias, BX, DX-result and SI-clobber persistence.

The prior 100-run checkpoint passed with the rebuilt Clang, LLD and WCC. The
real WCC references for the tested `__watcall`, `__cdecl` and `__stdcall`
functions are unaliased, so the fixture verifies symbol decoration in addition
to the ABI checks. Before the register-pair fix, the pair-exhaustion positive
case failed at LLVM O0/WCC `-od`; both deliberate pair-corruption variants
fail as expected. The exact WCC register/stack observations are captured in
`../asm-observations/watcall-multiword.wdis.txt`.

The current 113-run fixture additionally checks a far-data pointer after a
scalar prefix in both compiler directions and unused-DX preservation across a
WatCall multiply. Each far-pointer callee reads a distinct global through the
passed pointer, and the compiler-specific wrong-result controls fail. The old
`missing_preservation` negative was removed: ordinary WatCall now independently
preserves unused argument registers, so removing the custom preservation
attribute is no longer an ABI violation for that call shape. The older run
records remain historical evidence for the previous implementation.
