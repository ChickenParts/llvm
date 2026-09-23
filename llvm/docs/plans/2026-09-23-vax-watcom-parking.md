# VAX and Watcom parking plan

**Goal:** preserve useful, reproducible consumer support and defer broader architecture/platform parity.

**Approach:** retain the integrated 32bb8a7fea55 checkpoint, resolve the two concrete outstanding acceptance questions, and publish explicit supported scope and restart criteria. Rooster drives VAX's initial milestone; ChickenOS ports drive later userspace work. Watcom stays an experimental, bounded compatibility profile rather than a complete replacement claim.

## Closeout gates

- [x] VAX: investigate SIMH interactive/menu behavior with LLVM and GNU control images. Record the root cause and passing supported routes, or an independently reproducible external blocker. Existing fresh native automatic boot and missing-kernel rejection remain evidence.
- [x] VAX: make the boot acceptance procedure reproducible from checked-in instructions/runner with explicit tool/image inputs, private output directories, hashes, marker assertions and a negative control. No wall-clock execution limits.
- [x] Watcom: measure whether unused-register preservation differs from genuine WCC for the questioned signature. Fix a demonstrated defect in the supported scope or precisely document/restrict an uncertified form; do not treat LLVM's current register mask as the ABI specification.
- [x] Refresh `llvm/docs/VAXBackendStatus.md`, `llvm/docs/IA16WatcomCompatibility.md` and the outdated Watcom roadmap with final acceptance and parking boundaries. Update architecture matrix's stale absence claim for VAX.
- [x] Run focused checks appropriate to any production changes. Existing combined checkpoint passed 49 VAX lit tests, 546 Watcom/IA16 lit tests, 112 mixed-runtime checks and native Rooster/Chick positive/negative boot checks; do not present those as testing subsequent production changes.
- [x] Independently review the production change and verify its regression evidence. Production fix `399f9d03e945` and VAX runner `4a3f1ecd900f` are committed/pushed. Final branch integration and parking status are recorded in #44/#46; broader scope remains open rather than falsely completed.

## Evidence and ownership

Use fresh `/tmp/vax-park-20260923` and `/tmp/watcom-park-20260923` evidence, mirrored to durable `/mnt/build` storage before finishing. Existing boot evidence is under `/mnt/build/parallel-acceptance-20260922/acceptance-20260923/`. Do not remove or rewrite experimental Patty workspaces or root `runtime-start.err`.

Parallel work is limited to the VAX menu investigation, the independent Watcom ABI measurement, and the VAX reproducibility review. Root coordinates production edits and integration. No new paid-agent budget is assigned by this plan.

## Closeout results

- VAX: the checked-in Ruby runner passed an independent positive/negative boot replay with source/tool/image hashes. Standard timeout-three reaches the menu; absent Rooster input/clock hooks are tracked in ChickenParts/Rooster#5. Automatic-default boot is the supported route; injected-input PSL remains unattributed.
- Watcom: a real WCC caller exposed unused DX corruption in a previously measured signature. Minimal callee-side preservation repair passed independent red/green execution with a retained bad-object control, all 546 focused tests, and all 113 strengthened mixed-runtime checks. The former 112-check checkpoint missed this preservation defect.
- The optimized WCC caller relies on DX; the unoptimized caller spills it. Three optimized-caller clobber controls replace two obsolete attribute-removal controls, yielding 113 checks.
- Fresh evidence is mirrored under `/mnt/build/parallel-acceptance-20260922/parking-20260923/`. No new paid-agent run was launched.
