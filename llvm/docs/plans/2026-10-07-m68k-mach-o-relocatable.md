# M68k NeXT Mach-O Relocatable Output Plan

> **For agentic workers:** This plan is approved by the delegated #82 task. Use the inline execution path; keep the feature branch isolated and request parent review before integration.

**Goal:** Make `ld64.lld -arch m68k -static -r` emit a valid `MH_OBJECT` for the bounded NeXT M68k vanilla-relocation subset used by the original libc startup objects.

**Architecture:** Select `MH_OBJECT` explicitly for `-r`, then use an object-specific writer path that preserves section bytes/alignment, emits retained M68k generic-vanilla relocation records, and keeps undefined symbols. Keep the existing executable/dylib/preload writer behavior unchanged. Reject unsupported partial-link modes and inputs before output is committed.

**Tech Stack:** LLD Mach-O C++, LLVM Mach-O object reader, `llvm-mc`/`llvm-readobj`, lit/FileCheck, CMake/Ninja, Ruby acceptance checker.

---

### Task 1: Add failing Mach-O `-r` regression fixtures

**Files:**
- Create: `lld/test/MachO/m68k-relocatable.s`
- Modify: `lld/test/MachO/CMakeLists.txt` only if this checkout requires explicit fixture registration

- [ ] Create two Mach-O M68k inputs with aligned text/data, a local section-relative relocation, external absolute and PC-relative vanilla relocations, undefined symbols, and zero-size FVMLIB boundary sections.
- [ ] Run `ld64.lld -arch m68k -static -r` and check it currently fails or emits the wrong file type.
- [ ] Add `llvm-readobj --file-headers --sections --relocations --symbols` checks for `MH_OBJECT`, section indices/alignments, relocation count/offset/symbol-or-section referents, and unresolved names.
- [ ] Add a subsequent final-link check with definitions for the previously undefined symbols and verify the linked image has `MH_EXECUTE` and expected contents.
- [ ] Add negative cases for non-M68k `-r`, unsupported relocations/section features, and options incompatible with the bounded object writer; require explicit diagnostics and no output file.

### Task 2: Select and validate the bounded partial-link mode

**Files:**
- Modify: `lld/MachO/Driver.cpp`
- Modify: `lld/MachO/Options.td`
- Modify: `lld/MachO/Config.h` only if a dedicated partial-link flag is needed

- [ ] Map `OPT_r` to `MH_OBJECT`.
- [ ] Permit the first implementation only for static M68k NeXT output and reject unsupported architectures/options before writer execution.
- [ ] Keep `-e start` accepted for the existing CSU recipe but ensure object output has no executable entry-point effect.
- [ ] Run the new positive and negative fixture checks to confirm the expected initial failure modes change without affecting ordinary links.

### Task 3: Preserve symbols and serialize M68k vanilla relocations

**Files:**
- Modify: `lld/MachO/Target.h`
- Modify: `lld/MachO/Arch/M68k.cpp`
- Modify: `lld/MachO/InputSection.cpp`
- Modify: `lld/MachO/OutputSection.h`
- Modify: `lld/MachO/Writer.cpp`
- Modify: `lld/MachO/SyntheticSections.cpp`

- [ ] Keep undefined symbols as `N_UNDF` entries and do not resolve them through dylib lookup in object mode.
- [ ] Preserve input section data and update local relocation fields for the merged output layout; preserve the external relocation addend while adjusting PC-relative fields for changed source offsets.
- [ ] Emit target-endian `GENERIC_RELOC_VANILLA` records using output section offsets and stable output symbol/section indices.
- [ ] Populate `section.reloff` and `section.nreloc`, retain empty `__fvmlib_init0`/`__fvmlib_init1`, and emit only object-appropriate segment/symbol-table load commands.
- [ ] Run the regression fixture and existing M68k Mach-O tests; keep all final-link tests unchanged and passing.

### Task 4: Exercise the original CSU objects and document the checkpoint

**Files:**
- Modify: `llvm/utils/nextstep/original/CsuTargets.cmake`
- Modify: `llvm/utils/nextstep/original/check-libc-csu-startup.rb`
- Modify: `llvm/docs/NeXTSTEPOriginalBuildPlan.md`

- [ ] Replace the expected `-r` capability failure with validation of the combined `MH_OBJECT`, retained `_main`/`_exit` references, resolved `__init_shlibs`, zero-sized FVMLIB boundaries, and relocation records.
- [ ] Build and run the actual `crt0-assembly.o` plus `init_shlibs.o` combine through the standalone feature-branch LLD.
- [ ] Link the resulting object with small definitions of startup imports and confirm final executable output; retain a diagnostic for intentionally unsupported partial-link input.
- [ ] Run `ninja check-lld`, focused `llvm-lit` tests, CSU adapter/object/combine Ninja targets, Ruby syntax checks, and `git diff --check` before committing and pushing.
