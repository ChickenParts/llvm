# VAX and Watcom parking plan

**Goal:** preserve useful, reproducible consumer support and defer broader architecture/platform parity.

**Approach:** retain the integrated 32bb8a7fea55 checkpoint, resolve the two concrete outstanding acceptance questions, and publish explicit supported scope and restart criteria. Rooster drives VAX's initial milestone; ChickenOS ports drive later userspace work. Watcom stays an experimental, bounded compatibility profile rather than a complete replacement claim.

## Closeout gates

- [ ] VAX: investigate SIMH interactive/menu behavior with LLVM and GNU control images. Record the root cause and passing supported routes, or an independently reproducible external blocker. Existing fresh native automatic boot and missing-kernel rejection remain evidence.
- [ ] VAX: make the boot acceptance procedure reproducible from checked-in instructions/runner with explicit tool/image inputs, private output directories, hashes, marker assertions and a negative control. No wall-clock execution limits.
- [ ] Watcom: measure whether unused-register preservation differs from genuine WCC for the questioned signature. Fix a demonstrated defect in the supported scope or precisely document/restrict an uncertified form; do not treat LLVM's current register mask as the ABI specification.
- [ ] Refresh `llvm/docs/VAXBackendStatus.md`, `llvm/docs/IA16WatcomCompatibility.md` and the outdated Watcom roadmap with final acceptance and parking boundaries. Update architecture matrix's stale absence claim for VAX.
- [ ] Run focused checks appropriate to any production changes. Existing combined checkpoint passed 49 VAX lit tests, 546 Watcom/IA16 lit tests, 112 mixed-runtime checks and native Rooster/Chick positive/negative boot checks; do not present those as testing subsequent production changes.
- [ ] Independently review the final diff, commit/push each completed unit, integrate by rebase, sync the primary checkout, and update #44/#46. Broader issues remain open and explicitly parked, not falsely completed.

## Evidence and ownership

Use fresh `/tmp/vax-park-20260923` and `/tmp/watcom-park-20260923` evidence, mirrored to durable `/mnt/build` storage before finishing. Existing boot evidence is under `/mnt/build/parallel-acceptance-20260922/acceptance-20260923/`. Do not remove or rewrite experimental Patty workspaces or root `runtime-start.err`.

Parallel work is limited to the VAX menu investigation, the independent Watcom ABI measurement, and the VAX reproducibility review. Root coordinates production edits and integration. No new paid-agent budget is assigned by this plan.
