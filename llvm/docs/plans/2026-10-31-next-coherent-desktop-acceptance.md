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

- [ ] Rebuild the full source kernel with the current shared compiler, preserving
  the accepted explicit SPL, lookup and privilege profiles. Verify generator
  identities, target layout, dependencies and final image receipts.
- [ ] Rebuild the original static runtime, genuine archive ordering/indirections,
  all WindowServer groups and source providers using the same compiler. Generate
  and restore the matched calibrated-color VM with the maintained initializer
  and semantic probes. Record actual guest execution or exact evidence reuse.
- [ ] Boot the coherent kernel/server/VM on a disposable accepted-parent child.
  Repeat Workspace, Edit and Terminal checks and add retained Preferences and
  Preview interaction, application close/relaunch and durable output checks.
- [ ] Exercise normal logout/login and desktop shutdown panels. Use only the
  existing disposable fixture account where present; do not modify real or
  retained authentication data to manufacture success. Distinguish login-panel,
  fixture-credential and automatic-login results.
- [ ] Compare retained SDK sound setup against matched retained/source service
  and device conditions for #279. Trace actual library calls before proposing a
  fix, then verify completion and cleanup where applicable.
- [ ] Inventory original AppKit/Workspace source closure and begin an external
  CMake/Ninja build without changing original makefiles or source inputs. Record
  missing source/generator inputs and genuine compiler failures independently.
- [ ] Review provenance and results independently, integrate maintained changes
  by rebase, push every commit and update existing tracking issues. Preserve
  useful screenshots in the requested Windows Pictures/NeXT directory.

The complete source-built OS, source AppKit/Workspace, retained-binary desktop
interoperability and SDK sound compatibility remain individually named gates.
