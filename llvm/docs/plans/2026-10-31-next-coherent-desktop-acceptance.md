# Coherent NeXTSTEP desktop qualification

Compiler/source pin: `52dbf1b91dcd27ba938fe00d4fdda5061ca29fe0`.
Related trackers: #97, #98 and #279. This follows the qualified ABI, sound-provider
and Terminal checkpoints; it does not relabel their earlier compiler cohorts.

## Build and execution boundaries

The shared compiler remains unchanged during this batch. Kernel and userspace
builds use its actual tool hashes and separately record source/profile inputs.
Fresh narrow consumer directories preserve all accepted images and receipts.
All original sources remain read-only; existing explicit repair profiles stay
visible. No additional source repair or language mode is implied by a failing
new consumer build.

Root coordinates at most two headless guest slots. Slot one is shared
sequentially by generation/archive qualification and final desktop acceptance;
slot two belongs to SDK sound comparison. Guests have fresh copy-on-write disks,
no elapsed test deadline, and explicit halt/reap and read-only export steps.

## Tasks

- [x] Rebuild the full source kernel with the current shared compiler, preserving
  the accepted explicit SPL, lookup and privilege profiles. Verify generator
  identities, target layout, dependencies and final image receipts.
- [x] Rebuild the original static runtime, genuine archive ordering/indirections,
  all WindowServer groups and source providers using the same compiler. Generate
  and restore the matched calibrated-color VM with the maintained initializer
  and semantic probes. Record actual guest execution or exact evidence reuse.
- [x] Boot the coherent kernel/server/VM on a disposable accepted-parent child.
  Repeat Workspace, Edit and Terminal checks and add retained Preferences and
  Preview interaction, application close/relaunch and durable output checks.
- [ ] Exercise normal logout/login and desktop shutdown panels. Use only the
  existing disposable fixture account where present; do not modify real or
  retained authentication data to manufacture success. Distinguish login-panel,
  fixture-credential and automatic-login results.
- [ ] Compare retained SDK sound setup against matched retained/source service
  and device conditions for #279. Trace actual library calls before proposing a
  fix, then verify completion and cleanup where applicable.
- [x] Inventory original AppKit/Workspace source closure and begin an external
  CMake/Ninja build without changing original makefiles or source inputs. Record
  missing source/generator inputs and genuine compiler failures independently.
- [x] Review provenance and results independently, integrate maintained changes
  by rebase, push every commit and update existing tracking issues. Preserve
  useful screenshots in the requested Windows Pictures/NeXT directory.

The complete source-built OS, source AppKit/Workspace, retained-binary desktop
interoperability and SDK sound compatibility remain individually named gates.

## Qualified coherent desktop checkpoint

The rebuilt mk108 kernel, source runtime archive, all 18 WindowServer groups,
source providers and calibrated-color VM run together using the pinned shared
compiler. The kernel is `d0280fcb05529d4ba2a628b266a522fa5b3a90daa79721175585e45330fae155`,
the server is `e6c3a076bf53c5c59cbe0d3441d4504dfc51fbe07e4df05efc3ea362606c94c4`,
and the matched VM is `069887107005aab5463982f7b7b0973e19a4cbcfbadb5bbfea6a2657248199fd`.
The original-runtime archive was genuinely reconstructed in the guest after 48
raw object hashes changed; it is not an archive copied from the prior cohort.

The retained Workspace, Preferences mouse/keyboard/display panes, Preview EPS
rendering, Terminal shell/external commands/file output, and normal application
quits pass. Dock-launched Edit creates, types, saves, closes and reopens a
document. Read-only extraction verifies the saved RTF and its two expected text
lines. The normal Workspace logout confirmation returns to the configured
default user's desktop; this does not qualify a manual credential login.
Selecting the normal Power Off button exits the owned emulator with status 0.
The durable guest log ends with Workspace exit, `halted by`, and syslog shutdown.
No root halt-request fixture was used for this final shutdown.

This is bounded usability acceptance, not an error-free desktop claim. Direct
shell Edit launch reports a DPS rangecheck and invalid result tag; an explicit
named-server launch cannot connect. The working dock launch also logs `flush`
and `nextimage` errors and has a blank application icon. Document rendering and
save/reopen nevertheless work. Preserve these diagnostics for #98 investigation;
do not infer a compiler regression or patch original sources from them.

Local evidence is under `next-coherent-desktop-52db-20261031`: `ACCEPTANCE.json`,
`extract-final/receipt.json`, the explicit `verify` Ninja target and the stopped
`guest/desktop-mig.qcow2` image. The verifier checks all exported hashes, actual
kernel/server/VM identities, saved document content, eight successful source
pswrap executions and three successful original-source MIG executions. The MIG
tool is the previously qualified libc generator, distinct from the rebuilt
kernel's generator; its exact executable and preprocessing receipts are retained.
All VM, NBD and debugger processes owned by this acceptance run are reaped.

Sixteen selected screenshots were copied and hash-verified in the requested
Windows Pictures/NeXT folder; shutdown and generator evidence are retained
alongside them. #280 tracks the source AppKit framework bring-up, while #279 and
#281 retain the separate SDK sound and received-message cleanup gates.

## Reviewed AppKit and sound groundwork

The AppKit checkpoint builds the original lex, yacc and pswrap tools, uses their
actual guest output, and stages original MIG interfaces with pinned inputs and
per-file receipts. The four maintained class targets validate 86 original
translation units: public 29, local 6, private 23 and other 28. A separate target
validates all eight generated wrapper objects. The complete 115-file diagnostic
inventory records the other 29 first failures: one missing `ldsyms.h` and 28
compiler or source diagnostics. This is compilation coverage, not AppKit linking
or runtime acceptance. Original sources remain unchanged; existing compiler
compatibility modes are scoped to the files that require them.

Independent review found output-redirection and stale guest-output defects in
the new helpers. The integrated fixes reject redirected output ancestors before
Ninja mutations, require fresh complete guest output and propagate failures.
Root independently reran the receipt suite (10 tests, 85 assertions), the actual
configured Ninja redirection-negative fixture, all four class groups, the eight
wrapper objects, the three generator binaries and the MIG receipt target.

The SDK sound branch contributes real retained-kernel control fixtures, observed
wire-layout decoding and reviewed owner/lifecycle primitives. Root reran the
three C invariant executables, their freestanding M68040 compilation and the
three Ruby model suites (14 tests, 53 assertions). These modules remain unlinked.
They do not repair #279 or #281: ingress before Mach copyout, atomic resource
handoff, per-owner queueing and shared-hardware arbitration still require live
kernel implementation and acceptance. The retained overlap probe completed both
streams but observed sequential PCM plateaus, so it establishes no general
mixing contract.

Integration uses root-owned rebased copies; contributor branches are preserved.
This batch changes only the external NeXT build/test overlay and planning
documents. LLVM/Clang/LLD implementation and the qualified shared compiler remain
unchanged at the tested 52db compiler cohort.
