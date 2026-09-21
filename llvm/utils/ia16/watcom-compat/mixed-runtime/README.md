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

The 26 checks cover LLVM O0/O1/O2 against Watcom `-od` and `-ox`:

- Both directions of 16-bit integer BX, BX/CX and DX-return calls.
- Both directions of caller-pop and routine-pop stack arguments.
- SI/DI/BP preservation and final SP balance around the mixed call sequence.
- A live LLVM SI value across a real Watcom callee declared `modify [si]`.
- Deliberate incorrect-result, corrupted-register and unbalanced-stack controls.
- At O2, removing the LLVM caller's SI-clobber annotation must fail the live-SI
  check. This verifies that the annotation affects execution, not just IR text.

Expected QEMU exits are 33 for positive runs, 67 for value failures (including
missing SI annotation), 69 for register corruption and 71 for stack imbalance.
`results.json`, command logs and compiler/linker/WCC SHA-256 identities are
written under `RUNS`. This measures the tested small-model integer subset;
it does not establish DOS startup, runtime-library compatibility, arbitrary
register groups, all memory models, C++ ABI parity, or physical 8086 execution.

On 2026-09-20 all 26 checks passed using the Watcom compatibility branch at
`5f86966e2bb8`, Open Watcom 2.0 beta WCC built January 7, 2025, and the locally
installed IA-16 linker. The adjacent PCH regression independently checks alias,
BX, DX-return and SI-clobber persistence through serialization and redeclaration.
