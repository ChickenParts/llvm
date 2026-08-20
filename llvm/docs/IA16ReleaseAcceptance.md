# IA-16 release acceptance

The canonical procedure is defined by:

- `IA16AcceptancePrompt.md` — operator handoff;
- `IA16AcceptanceTesting.md` — complete evidence matrix;
- `IA16InteroperabilityTesting.md` — foreign producer/consumer matrix;
- `IA16HugePointerSemantics.md` — AS4 contract;
- `llvm/utils/ia16/run-acceptance.py` — reproducible in-tree runner.

A candidate is releasable only when it is an immutable, clean commit descended
from `agent/ia16-full-matrix`, all required in-tree gates pass with assertions,
and all required foreign-tool, executable-format, emulator, and hardware gates
pass. Acceptance does not authorize a merge; the operator returns evidence and
the development session performs any direct fast-forward after review.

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
