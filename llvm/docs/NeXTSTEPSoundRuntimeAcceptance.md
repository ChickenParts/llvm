# Original sound runtime acceptance

This continues the approved #82 original component/runtime milestone using
sound-33 from the immutable NeXTDSP archive and the complete rebuilt PROF
installation. The separate #98 agent attempts original WindowServer/DPS
packages using its existing CMake overlay.

- [ ] Select deterministic original sound-library operations independent of
  audio hardware and the sound server. Check literal expected values/bytes,
  original allocation/free/header/error behavior where supported, and useful
  negative inputs. Derive semantics from archived implementation and headers.
- [ ] Add an isolated leaf CMake module, C fixture, and Ruby provenance checker.
  Compile with -pg; use ordinary driver linking against rebuilt GCRT0,
  libsys_p.a, and queried compiler-rt. Require selected original object
  provenance, no undefined symbols or SDK dynamic-library imports.
- [ ] Root integrates the leaf, independently executes its maintained Ninja
  checks, and runs the exact payload in a fresh disposable NeXTSTEP guest.
  Preserve explicit check count, zero failures, shell status, payload hashes,
  profiling output, and frozen evidence.
- [ ] Rebase accepted work into metachicken, push each commit, and record #82
  evidence. Package compilation alone does not establish runtime acceptance.

Root owns integration and guest testing; each Luna xhigh implementation agent
owns its private worktree. The shared compiler remains on tested canonical
code. Original sources, SDK, disk and ROM inputs stay unchanged. All artifacts
remain under /mnt/build/llvm/. No new paid-agent budget is assumed.

## Results

Implementation and guest acceptance are pending. Sound hardware, full API
coverage, WindowServer execution and complete source-built OS acceptance
remain separate gates.
