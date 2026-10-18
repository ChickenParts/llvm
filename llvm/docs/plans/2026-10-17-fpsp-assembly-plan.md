# Original FPSP assembly acceptance plan

Continue the approved #97 original-source CMake/Ninja workstream. Original
Makefiles and source/generated text stay unchanged. The prior converter guest
receipt is `/mnt/build/llvm/next-fpsp-generator-20261017/RESULT.json`; it records
74 successful conversions and 37 repeat comparisons.

Goal: consume only verified converter outputs and expose native assembly gaps.
Architecture: an optional `NEXT_KERNEL_FPSP_DIR` input extends Fpsp.cmake. A Ruby
verifier validates the source manifest, converter hash, exact 111 statuses and
all transferred input/first/repeat output hashes before byte-preserving copies.
Preprocessing and assembly remain separate Ninja commands. No source adapter,
replacement translator, generated text edits, opcode injection or suppression.

- [x] Add `llvm/utils/nextstep/kernel/generated-fpsp.rb` taking pinned manifest,
  guest execution root, current converter executable and optional destination.
  Require format `next-original-fpsp-execution-v1`; exact ordered outputs from
  literal SA list plus fpsp.h; source-manifest digest, transferred original inputs,
  converter binary, first/repeat hashes and every status must agree. Reject path
  escapes/symlinks and destination overlap with read-only inputs; copy unchanged.
- [x] Extend `cmake/Fpsp.cmake` with optional verified output identity/copy,
  `kernel-fpsp-preprocess` (36 original assembly streams, explicit
  assembler-with-cpp), `kernel-fpsp-objects` (MC68040 native assembly) and
  `kernel-fpsp-relocatable` (original-order `ld64.lld -r` aggregate) targets.
  Include original NeXT predefines and selected explicit ASM flags. Track
  compiler/linker/verifier, identity targets, copied header, input streams and
  preprocessor depfiles. Require opt-in output root disjoint from build inputs.
- [x] Root runs positive identity and negative tampered receipt/output controls
  on independent fixture copies below /mnt/build/llvm. Configure existing
  issue185-kernel build, preserving original generator binary/receipt identity.
  Run Ninja preprocessing and all object attempts with -k0; retain full logs.
- [x] Isolate representative native failures without changing consumer text;
  deduplicate against #188 and other issues. Make narrowly scoped compiler fixes
  only when root cause and independent instruction encoding references justify
  them. Larger unsupported slices get explicit tracking and acceptance criteria.
- [x] Independent scope/quality review, rerun affected checks, record actual
  coverage/limits in NeXTSTEPMachFpspAcceptance.md and kernel/README.md.
  Commit and immediately push; integrate by rebase, push metachicken, update #97.
  Update shared compiler only if independently tested compiler code changes.
