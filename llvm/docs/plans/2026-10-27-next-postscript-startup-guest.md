# Original PostScript startup qualification

Goal: apply genuine original indr processing to fresh POSTSCRIPT startup objects
and qualify their bounded startup contract with the current O0/O1 static libc.
This continues the reviewed raw-CSU work; it does not resolve WindowServer's
separate prototype or original-source defects.

- [ ] Root: build profile-specific raw pscrt0 through maintained Ninja targets,
  retain source/command/compiler hashes, and create a new owned headless child
  of the frozen accepted current-runtime guest. Preserve every prior artifact.
- [ ] Root: transfer raw startup, each matching accepted IND_LIST and original
  indr; run original indr -n, persist explicit statuses, sync/stop/freeze and
  independently extract/verify inputs and transformed objects.
- [ ] Terra 6.1 High: add an authored startup-hook fixture and explicit object
  targets. The fixture's real test-only _objcInit function counts invocations;
  ordinary startup must call it and POSTSCRIPT must skip it. Check startup
  arguments/globals without changing original consumer source or initialization.
  Expected-count objects support positive and crossed negative guest controls.
- [ ] Root: review fixture specification then quality; link bounded startup,
  allocation, port-state and passwd programs with matching new CSU/runtime,
  plus hook positive/negative controls. Require no undefineds or retained shared
  loads. Execute in the owned source-kernel child and independently verify the
  stopped disk's statuses and exact executable/controller bytes.
- [ ] Root: stop all owned guests/NBD processes, verify parent/compiler/source
  identities, commit/push results, integrate by rebase and update #217.

Artifacts: /mnt/build/llvm/next217-postscript-guest-20261027/.
The compiler remains 380159f0ce0e; accepted runtime/guest evidence comes from
next217-current-replay-20261027 and the current immutable import profiles.
Raw pscrt0 is rebuilt separately in the existing owned O0/O1 preparation builds.
Retained SDK bootstrap dependencies, separate libdb/compiler-rt, the three
previously approved source repairs and full-libc/WindowServer limits remain.
The authored hook fixture does not qualify an actual Objective-C runtime.
