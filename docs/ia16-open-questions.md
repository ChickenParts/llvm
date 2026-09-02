# IA-16 open questions and known issues

This page tracks unresolved engineering questions after the original Phase-1
bring-up. Historical crashes and missing-format notes that have since been
implemented belong in Git history, not in the active blocker list.

## Release validation

### Complete one exact-candidate build

The latest retained hosted validation reached the backend/tool build but failed
because `X86MCCodeEmitter.cpp` instantiated `MCValue` without directly including
`llvm/MC/MCValue.h`. Add the complete definition, preserve a source regression,
and rerun the entire assertions-enabled build. A successful `clangBasic` target
is not enough.

### Produce authoritative 86Box evidence

86Box is the required full-system release gate. The retained runtime-67 record
contains only skipped steps and is not tied to a usable candidate SHA. A new run
must preserve the exact 86Box version, machine/chipset profile, CPU/RAM settings,
ROM and BIOS hashes, storage image hashes, DOS version, configuration and
command line, textual capture, and deterministic result marker.

Physical hardware is optional supplemental evidence. Missing physical evidence
is non-blocking; a configured physical run that fails is authoritative.

### Consolidate acceptance evidence

The repository has many numbered implementation, automation, and diagnostics
branches. Before pruning them, cut one immutable candidate, produce a complete
acceptance archive outside ephemeral Actions retention, and create one canonical
evidence index. See `llvm/docs/IA16RepositoryCleanup.md`.

## Supported-boundary questions

### Segmented atomics

Segmented atomics are intentionally unsupported and must produce a stable
diagnostic. Supporting them later requires an explicit ABI and runtime contract;
ordinary non-atomic lowering is not acceptable.

### Pentium compiler-matrix coverage

Pentium and Pentium MMX names are recognized and form an assembler/frontend
boundary, but the canonical release matrix currently ends at 80486. Expanding
the matrix should be a deliberate contract change with corresponding codegen,
assembler-floor, runtime, and documentation coverage.

### Debug information across segmented code/data

Current acceptance must verify that line tables and full debug information do
not corrupt object emission in every model and format. Rich debugger semantics
for segmented addresses remain a separate compatibility question and should not
be inferred from successful object generation alone.

### Additional full-system emulators and physical machines

Bochs and physical PCs can add confidence against independent emulator bugs and
real-silicon behavior. They are optional supplemental gates, not substitutes for
the required DOSBox-X, QEMU, and 86Box evidence.
