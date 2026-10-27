# Approved WindowServer compiler mode and two source repairs

Bryce explicitly selected "Approve mode and two repairs" on 2026-10-27 after
reviewing this design and the exact patches. This authorizes the bounded
default-off mode and exactly the two verified derived-source profiles below.
PostScript packaging and runtime closure investigations remain independent.
The mouse-return and trace-coordinate candidates remain unapproved.

## Default-off prototype argument mode

Propose -fgnu-prototype-pointer-conversion, initially only in GNU89 C. Permit
incompatible object-pointer arguments to actual function prototypes through the
existing destination conversion with a visible warning in the existing group.
Normal -Werror and explicit group escalation must remain fatal. Strict defaults,
C++, C99+, assignment/initialization/return diagnostics, non-prototype calls,
function-pointer parameter conversions, aggregates, argument counts, ARC,
qualifiers and address spaces remain unchanged. Ambiguous cases keep the error.
Do not enable implicitly by target or combine with GNU K&R mode implicitly.

The concrete case passes NXPrintPageMessage* to msg_send's msg_header_t*
parameter; msg_header_t is its first member. Archived cc-31.1 source warns and
converts such pointers. This is source evidence, not a historical binary run
or proof of full server safety. Tests must verify opt-in target IR/ABI,
warning visibility/Werror, strict defaults and every excluded category before
feature-compiler qualification and any incremental shared-toolchain rollout.

Existing per-file -Wno-error=incompatible-pointer-types was tested: it also
demotes pointer initializations and overrides general -Werror. It is broader
than this proposal. Suppressing diagnostics or adding original-source casts is
outside scope. The no-change alternative keeps the current failure strict.
Exact probes: /mnt/build/llvm/next167-prototype-policy-20261027/REPORT.md.

## Two exact, source-supported repair proposals

If approved, apply only through separate verified default-off derived profiles,
leaving archived originals unchanged. Validate original/patch/derived hashes,
default-off identity rejection, target compilation and bounded call/storage/
cleanup behavior before consumer acceptance.

- fonts/cacheimpl.c: supply the missing cache argument to DisposeEntry and
  FreeHdr, preserving original cleanup-function and ownership choices. Patch:
  /mnt/build/llvm/next167-source-proposals-20261027/cacheimpl.patch.
  SHA-256 eff42bad4c3fa66f56bae9f55a90dd5a87a7e772e51988c33f94867940b48de3.
- fonts/fontshow.c: pass args->matrix instead of its address to the function
  writing the full matrix, matching existing correct calls and caller storage.
  Patch: /mnt/build/llvm/next167-source-proposals-20261027/fontshow.patch.
  SHA-256 3bb1d48e43621ce43987f7ff100c0de321f92464bf2e84b4ce5beed83da630be.

Only these exact edits would be authorized. TestMouseRect's consumed missing
return and DEVELOP trace coordinate conversions remain unresolved behavioral
choices and are excluded. Full source/caller reasoning and in-memory derived
hashes: /mnt/build/llvm/next167-source-proposals-20261027/{REPORT.md,manifest.json}.
Archived originals remain unchanged. Approved derived implementations and
compiler work are in progress and require independent review and acceptance.
