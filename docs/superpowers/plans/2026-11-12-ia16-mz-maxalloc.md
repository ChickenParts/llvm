# IA-16 MZ maximum allocation implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox syntax for tracking.

**Goal:** Let ELF LLD bound the maximum additional paragraphs in MZ headers without changing the default or minimum allocation and DOS load invariants.

**Architecture:** Parse a three-state MZ option (default, computed minimum, explicit paragraph count) into ELF linker configuration. Validate the explicit value against the computed minimum immediately before writing the MZ header. Cover the CLI contract in LLD lit tests and the consumer path in a Ruby model-matrix and DOS EXEC acceptance.

**Tech Stack:** LLVM TableGen option definitions, LLD ELF driver/writer, lit/FileCheck, Ruby/Ninja, Clang/LLD, NASM, FreeDOS/QEMU.

---

## Files and responsibilities

- lld/ELF/Options.td: expose the joined/separate linker option and its help text.
- lld/ELF/Config.h: store whether the option is absent, minimum, or a numeric count.
- lld/ELF/Driver.cpp: parse values, reject malformed/out-of-range values, and reject explicit use for non-MZ output.
- lld/ELF/Writer.cpp: compare an explicit count with computed minAlloc; select and serialize e_maxalloc.
- lld/test/ELF/ia16-mz-maxalloc.test: test header values and option diagnostics.
- llvm/utils/ia16/mz-runtime/test_maxalloc_models.rb: compile/link small images for all five models and verify header invariants without editing image bytes.
- llvm/utils/ia16/mz-runtime/README.md: document the maintained acceptance command and its checks.
- lld/docs/ld.lld.1: document the new command-line option.

## Task 1: Add the LLD regression test

**Files:**
- Create: lld/test/ELF/ia16-mz-maxalloc.test

- [ ] **Step 1: Write tests for the default, minimum, and explicit numeric values.** Use split-file to build a text-only IA-16 object. Link the default image, an image with --mz-maxalloc=minimum, an image with a numeric count equal to e_minalloc, a larger valid count, zero for an image whose e_minalloc is zero, and 65535. Check header words at offsets 10 and 12 with od and FileCheck; the existing default must retain 0xffff.
- [ ] **Step 2: Add negative command lines** for a value one paragraph below e_minalloc, malformed text, 65536, a negative number, and valid use with non-MZ output. Match focused diagnostics with FileCheck.
- [ ] **Step 3: Run the test against the current LLD** and confirm it fails because the option is not implemented, rather than because the fixture or FileCheck command is malformed.

Run: llvm-lit -v lld/test/ELF/ia16-mz-maxalloc.test

Expected before implementation: the new-option commands fail with an unknown-option diagnostic.

## Task 2: Implement option parsing and MZ header selection

**Files:**
- Modify: lld/ELF/Options.td
- Modify: lld/ELF/Config.h
- Modify: lld/ELF/Driver.cpp
- Modify: lld/ELF/Writer.cpp

- [ ] **Step 1: Define the option and configuration state.** Use an enum with Default, Minimum, and Value states plus a 16-bit numeric field initialized to 65535.
- [ ] **Step 2: Parse the last --mz-maxalloc argument.** Accept the exact keyword minimum; otherwise parse the value using LLD's base-detecting unsigned integer helper and reject values above 65535. Report malformed and out-of-range inputs before output writing.
- [ ] **Step 3: Validate output format.** In checkOptions, reject any non-default option state unless --oformat=mz selected MZ output.
- [ ] **Step 4: Select the header value after minalloc calculation.** Keep the current stack and minAlloc logic unchanged. Reject explicit numeric counts below minAlloc; set maxAlloc to minAlloc for Minimum, to the parsed number for Value, and to 0xffff for Default.
- [ ] **Step 5: Run the new test and inspect the full MZ layout test.** The new test must pass and lld/test/ELF/ia16-mz-layout.test must retain its current SS:SP, minalloc, entry, and relocation checks.

Run: llvm-lit -v lld/test/ELF/ia16-mz-maxalloc.test lld/test/ELF/ia16-mz-layout.test

## Task 3: Add all-model header acceptance

**Files:**
- Create: llvm/utils/ia16/mz-runtime/test_maxalloc_models.rb
- Modify: llvm/utils/ia16/mz-runtime/README.md

- [ ] **Step 1: Add a Ruby runner** that compiles the same freestanding minimal C program with tiny, small, medium, compact, and large memory-model flags, links each image as MZ once with the default and once with minimum, and records commands and results below /mnt/build/llvm/.
- [ ] **Step 2: Inspect emitted MZ headers in Ruby.** Verify the MZ signature, e_minalloc, e_maxalloc, SS:SP, file/load size, and relocation entries. Do not mutate or repair the linked executable. Confirm that all other inspected fields agree between default and minimum images and that minimum equals e_minalloc.
- [ ] **Step 3: Add explicit numeric checks** for the minimum, one above minimum, zero when minimum is zero, and 65535; confirm below-minimum and range errors.
- [ ] **Step 4: Document the runner's exact inputs and command.** Keep tool and output paths explicit, and state that the matrix is a header invariant test, separate from a DOS runtime test.

## Task 4: Verify the Clang driver and DOS EXEC path

**Files:**
- Modify: llvm/utils/ia16/mz-runtime/README.md if additional instructions are needed.

- [ ] **Step 1: Use the immutable ChickenDOS #301 medium runtime stage.** Keep its installed prefix read-only and direct Clang's linker search to the feature LLD executable.
- [ ] **Step 2: Link a medium-model MZ parent/child fixture through Clang with -Wl,--mz-maxalloc=minimum.** Confirm the resulting header directly; do not patch its bytes.
- [ ] **Step 3: Run the existing DOS parent/child acceptance under the staged FreeDOS image and its memory cap.** The parent must successfully EXEC the child and report the expected child result. Record the headless QEMU invocation and verify that the owned guest exits.
- [ ] **Step 4: Compare with a default-maximum image.** Confirm the default remains 0xffff; the failure control must reproduce the allocation/EXEC failure if the fixture's memory cap makes that outcome deterministic.

## Task 5: Verify and publish the feature branch

- [ ] **Step 1: Run the focused LLD tests and all-model Ruby matrix** with the coherent LLD ELF build for this branch. Config layout changes require rebuilding the complete LLD ELF closure; do not link mixed objects.
- [ ] **Step 2: Run the medium DOS EXEC test** using the same Clang/LLD pair and immutable runtime inputs.
- [ ] **Step 3: Run git diff --check, inspect the final diff and source revision, and confirm the feature worktree is clean after commits.**
- [ ] **Step 4: Commit the implementation separately from the design/test stage and push only work/ia16-mz-maxalloc-20261113 to github.** Do not open a pull request or update canonical/shared branches.
