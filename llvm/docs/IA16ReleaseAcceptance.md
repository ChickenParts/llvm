# IA-16 release acceptance

The canonical procedure is defined by:

- `IA16CurrentStatus.md` — dated candidate and evidence status;
- `IA16AcceptancePrompt.md` — operator handoff;
- `IA16AcceptanceTesting.md` — complete evidence matrix;
- `IA16InteroperabilityTesting.md` — foreign producer/consumer matrix;
- `IA16HugePointerSemantics.md` — AS4 contract;
- `llvm/utils/ia16/run-acceptance.py` — reproducible baseline harness;
- `llvm/utils/ia16/run-release-acceptance.py` — canonical combined release
  runner.

A candidate is releasable only when it is one immutable, clean commit, all
required in-tree gates pass with assertions, and every required foreign-tool,
executable-format, and emulator gate passes against that exact commit.
Acceptance does not authorize a merge by itself; the evidence must first be
reviewed and tied to the candidate SHA.

## Runtime policy

DOSBox-X, QEMU, and 86Box are required and complementary:

- DOSBox-X exercises the DOS program and loader environment;
- QEMU exercises the BIOS/boot path and an independent CPU implementation;
- 86Box is the required full-system gate, exercising a configured period BIOS,
  chipset, DOS loader, executable relocations, and generated machine code.

A passing 86Box run is **full-system emulation evidence**, not a claim that the
program ran on physical hardware. Physical hardware is valuable supplemental
evidence for real-silicon errata, electrical timing, expansion buses, and
peripherals not faithfully modeled by an emulator, but it is not a mandatory
release gate for this project. If a physical-hardware hook is configured and
fails, that failure is authoritative and release-blocking; simply not providing
the optional hook is non-blocking.

## Compiler matrix and evidence

The combined runner executes the baseline harness and the complete 1,800-cell
compiler matrix against the same pinned checkout:

- five CPU floors;
- five memory models;
- six optimization levels;
- three debug modes;
- ELF and OMF;
- default and soft-float modes.

Every matrix cell retains its object, compiler log, disassembly, emitted
assembly, and CPU-floor audit log. The audit reparses that assembly with the
built `llvm-mc` at the cell's exact IA-16 triple and `-mcpu` value. Tool paths
and hashes, artifact paths, sizes, and SHA-256 digests are part of the schema-3
evidence and are independently checked before a run can pass.

The report archive must include provenance, tool hashes, commands, logs,
generated inputs and outputs, linker maps, object and relocation dumps, runtime
captures, minimized reproducers for failures, and a machine-readable manifest.
Missing required external tools are `UNAVAILABLE`, never `PASS`. Missing
optional physical-hardware evidence is also `UNAVAILABLE`, but does not prevent
an otherwise complete result from being `ACCEPT`.

Release-blocking behavior includes compiler crashes, verifier failures, invalid
or CPU-inappropriate machine code, incorrect near/far/huge ABI behavior,
unsupported operations without stable diagnostics, malformed OMF/ELF records,
silent relocation narrowing, incorrect archive extraction, executable-format
corruption, and runtime divergence from deterministic markers or digests.
