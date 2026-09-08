# IA-16 release acceptance

The canonical procedure is defined by:

- `IA16AcceptancePrompt.md` — operator handoff;
- `IA16AcceptanceTesting.md` — complete evidence matrix;
- `IA16InteroperabilityTesting.md` — foreign producer/consumer matrix;
- `IA16HugePointerSemantics.md` — AS4 contract;
- `llvm/utils/ia16/run-acceptance.py` — reproducible baseline harness;
- `llvm/utils/ia16/run-release-acceptance.py` — canonical combined release
  runner.

A candidate is releasable only when it is an immutable, clean commit on the
candidate branch named by the development session, all required in-tree gates
pass with assertions, and all required foreign-tool, executable-format,
emulator, and hardware gates pass. Acceptance does not authorize a merge; the
operator returns evidence and the development session performs any direct
fast-forward after review.

The combined runner executes the baseline harness and the complete 1,440-cell
compiler matrix against the same pinned checkout. Every matrix cell retains its
object, compiler log, disassembly, emitted assembly, and CPU-floor audit log.
The audit reparses that assembly with the built `llvm-mc` at the cell's exact
IA-16 triple and `-mcpu` value. Tool paths and hashes, artifact paths, sizes, and
SHA-256 digests are part of the schema-3 evidence and are independently checked
before a run can pass.

The report archive must include provenance, tool hashes, commands, logs,
generated inputs/outputs, linker maps, object/relocation dumps, runtime captures,
minimal reproducers, and a machine-readable manifest. Missing external tools are
`UNAVAILABLE`, never `PASS`. A candidate with unavailable required release gates
may be `CONDITIONAL` but not `ACCEPT`.

Release-blocking behavior includes compiler crashes, verifier failures, invalid
or CPU-inappropriate machine code, incorrect near/far/huge ABI behavior,
unsupported operations without stable diagnostics, malformed OMF/ELF records,
silent relocation narrowing, incorrect archive extraction, executable-format
corruption, and runtime divergence from deterministic markers or digests.
