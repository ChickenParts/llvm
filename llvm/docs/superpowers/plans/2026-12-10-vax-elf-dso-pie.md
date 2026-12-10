# VAX ELF DSO and PIE Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Enable LLD to link VAX ET_DYN shared objects and PIEs with GNU-compatible GOT/PLT and runtime RELA relocations while preserving existing static GOT32 behavior.

**Architecture:** Reuse LLD's generic `.got`, `.got.plt`, `.plt`, and dynamic RELA machinery. Keep the VAX ABI's canonical one-entry-per-symbol GOT; put the GOT32 addend on that slot's GLOB_DAT relocation, clear it from the PC-relative slot-address displacement, and change operand specifier `0xef` to `0xff` only for an allocated dynamic GOT entry. Use the GNU VAX 12-byte PLT header/entry layout and GOTPLT call convention.

**Tech Stack:** LLD ELF C++, `yaml2obj` synthetic ELF tests, LLVM lit/FileCheck, and a private Ninja overlay.

**Spec:** ChickenParts/llvm#44, comment 7575195595, plus the task handoff describing GNU VAX relocation and PLT semantics.

## Global Constraints

- Base source revision is `1e5206095195`; work only in `.worktrees/vax-dynamic-link`.
- Do not mutate `/mnt/build/llvm/powerpc`, shared compiler tools, or consumer sources.
- Retain static `R_VAX_GOT32` direct field-end behavior (`S + A - (P + 4)`, operand `0xef`).
- Use the corrected GNU VAX relocation numbers supplied by the parent for the private overlay.
- Use Ninja for builds; do not use Python or timeout wrappers.
- Test relocation-free DSO/PIE output before general dynamic relocations.

## Review Focus

- A local or hidden GOT32 symbol must remain direct PC-relative and allocate no GOT entry.
- A preemptible GOT32 reference must use one canonical symbol slot, preserve nonzero `A` in GLOB_DAT, and set only the dynamic operand to indirect.
- Conflicting GOT addends cannot produce thread-schedule-dependent slot contents; the implementation must diagnose the conflict rather than allocate per-addend slots.
- PLT32 call sites must target GOTPLT slots, with the GNU 12-byte PLT sequence and `JMP_SLOT` addend convention.
- Local absolute 32-bit references in PIC output must use `RELATIVE`; preemptible PC32 references must retain `PC32` dynamic relocations.

## Files

- Modify `lld/ELF/Arch/VAX.cpp` for VAX relocation scanning, dynamic relocation classes, and PLT/GOTPLT bytes.
- Modify `lld/ELF/Target.h` and `lld/ELF/Relocations.cpp` only for a default-zero target hook that supplies a GOT relocation addend to generic `addGotEntry`.
- Add focused tests under `lld/test/ELF/` for relocation-free ET_DYN, GOT32 dynamic addends/local relaxation, PLT32/GOTPLT, and RELATIVE/PC32 dynamic records. Keep `vax-got32-static.yaml` as the unchanged static regression.

## Tasks

### Task 1: Enable relocation-free VAX ET_DYN output

- [x] Add an ELF32 EM_VAX test using an explicit PHDRS script to require one RX `PT_LOAD` at virtual address zero and no runtime relocations.
- [x] Run the test against the baseline and verify it fails only with the current shared-object/PIE rejection.
- [x] Remove the VAX constructor rejection and verify the new shared-object and PIE cases pass while `vax-got32-static.yaml` remains green.

### Task 2: Add GNU-compatible VAX dynamic GOT, PLT, and RELA handling

- [ ] Add synthetic YAML tests for preemptible GOT32 with nonzero addend, hidden/local GOT32, GOT addend conflict, PLT32 call-site bytes, PLT/GOTPLT contents, and `GLOB_DAT`, `JMP_SLOT`, `RELATIVE`, and `PC32` records.
- [ ] Verify the new tests fail against the no-dynamic VAX backend.
- [ ] Implement the canonical GOT-addend hook, VAX relocation scan handling, dynamic relocation mapping, and 12-byte PLT/GOTPLT writers.
- [ ] Run the focused ELF lit tests through the private two-edge Ninja overlay, compare the dynamic VAX image with the GNU oracle where applicable, and rerun the static GOT32 regression.
