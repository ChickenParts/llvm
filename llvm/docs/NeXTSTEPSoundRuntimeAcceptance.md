# Original sound runtime acceptance

This continues the approved #82 original component/runtime milestone using
sound-33 from the immutable NeXTDSP archive and the complete rebuilt PROF
installation. The separate #98 agent attempts original WindowServer/DPS
packages using its existing CMake overlay.

- [x] Select deterministic original sound-library operations independent of
  audio hardware and the sound server. Check literal expected values/bytes,
  original allocation/free/header/error behavior where supported, and useful
  negative inputs. Derive semantics from archived implementation and headers.
- [x] Add an isolated leaf CMake module, C fixture, and Ruby provenance checker.
  Compile with -pg; use ordinary driver linking against rebuilt GCRT0,
  libsys_p.a, and queried compiler-rt. Require selected original object
  provenance, no undefined symbols or SDK dynamic-library imports.
- [x] Root integrates the leaf, independently executes its maintained Ninja
  checks, and runs the exact payload in a fresh disposable NeXTSTEP guest.
  Preserve explicit check count, zero failures, shell status, payload hashes,
  profiling output, and frozen evidence.
- [x] Rebase accepted work into metachicken, push each commit, and record #82
  evidence. Package compilation alone does not establish runtime acceptance.

The accepted implementation and WindowServer compatibility/provenance
checkpoint were rebased into `metachicken` at `958d23319930`. The shared source
was rebased to that revision and its existing Ninja tool targets updated
successfully (27 actions). No LLVM build configuration was changed.

Root owns integration and guest testing; each Luna xhigh implementation agent
owns its private worktree. The shared compiler remains on tested canonical
code. Original sources, SDK, disk and ROM inputs stay unchanged. All artifacts
remain under /mnt/build/llvm/. No new paid-agent budget is assumed.

## Results

The root independently built `nextstep-original-libsys-prof-sound-runtime`
and ran `nextstep-test-original-libsys-prof-sound-runtime` with Ninja against
the complete rebuilt PROF installation and shared compiler `ccc9f1931b3c`.
The linked payload has no undefined symbols or SDK dynamic-library imports;
11 checked symbols originate in original `utilsound.o`, `filesound.o`,
`convertsound.o`, and `sounderror.o` archive members.

Original NeXTSTEP 3.1 (mk-149.22) executed the exact payload with **46 checks,
zero failures, and shell exit status 0**. Checks cover allocation/free,
headers, literal negative-input error values, exact serialized sound-file
bytes, readback, and CPU mu-law conversion. The extracted guest executable
matches the host payload SHA-256
`b3eb2439b807b4a2251cbb70b6ac9a38886e443699f96a545a6e1bba4630193a`.
Profiling output is nonempty (70,480 bytes).

Frozen disk, screenshot, extracted executable/profiling output, link map,
installation receipt, and hashed acceptance bundle are preserved under
`/mnt/build/llvm/nextstep-bringup/guest-runs/next82-sound-runtime-20261012`.
The maintained fixture and checker are under `llvm/utils/nextstep/original`.
Sound hardware, full API coverage, WindowServer execution and complete
source-built OS acceptance remain separate gates.
