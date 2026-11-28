# LLD Win9x VxD Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task by task. Steps use checkboxes for tracking.

**Goal** — Link i386 Microsoft COFF objects and static archives into standalone, relocatable Windows 9x LE drivers with `lld-link /VXD`, then build and qualify Chicago’s `VIP.386`. [LLVM #359](https://github.com/ChickenParts/llvm/issues/359)

**Architecture** — Keep COFF input parsing, symbol resolution, archive extraction, and section liveness in the existing COFF driver. A VxD adapter will collect live sections and translate relocations into an LE image description. A separate writer will serialize that description without access to COFF chunks, PE image layout, or guest-specific code.

**Tools** — Clang, LLVM MC and archiver, LLD, Ninja, LLVM regression tests, an independent Ruby decoder, and disposable headless Chicago and retail Windows 95 guests.

## Contract and reference inputs

- The normal invocation is `lld-link /MACHINE:X86 /VXD /NODEFAULTLIB /DEF:sample.def /OUT:sample.vxd ddb.obj control.obj services.lib`. Clang’s `i386-pc-windows-msvc` target already emits `COFF-i386` with `IMAGE_REL_I386_DIR32` references. A `.386` output name selects the filename only.
- The baseline linker rejects LE output. The measured retail `VIP.386` has three objects, 15 pages, an ordinal-1 entry, 3,959 bytes of fixup records, device ID `0x0489`, and DDK version `0x0400`. Use it locally to check table and loader conventions. Generate the checked-in fixtures from original test code.
- Match the DDK’s `LIBRARY`, `EXETYPE DEV386`, `SEGMENTS`, and `EXPORTS` form. Qualify the `VXD name [DYNAMIC]` form against a known-working static/dynamic pair. Use an explicit Device Descriptor Block (DDB) at export ordinal 1. The DDB supplies the device ID and DDK version. Keep its driver major/minor version distinct from the optional file version resource. [Microsoft DDK module definition example](https://techshelps.github.io/MSDN/WIN95DDK/HTML/S2305.HTM) · [Open Watcom’s DDB-to-header implementation](https://github.com/open-watcom/open-watcom-v2/blob/master/bld/wl/c/loadflat.c)
- Support Clang/MASM-compatible COFF objects and normal static COFF archives. Use explicit module-definition imports as the initial import interface. Diagnose PE short import libraries until their thunk and address-slot semantics are qualified for VxD output. ELF and OMF input, OS/2 LX output, and replacing the fixed-address `VMM32.VXD` conversion have separate requirements.
- Use ordinary VxD service calls for the loadable fixture. Chicago’s current loader skips external LE module fixups, so an independent decoder must verify import bytes even when the service fixture passes. Check conventional module-import resolution separately on the actual loaders and record the supported behavior.

## 1. Establish the fixtures and reference decoder

**Files** — Add `lld/test/COFF/vxd-baseline.test`, `lld/test/COFF/Inputs/vxd-ddb.s`, and `lld/test/COFF/Inputs/decode-vxd-le.rb`.

- [ ] Pin the local retail `VIP.386` hash and a static/dynamic reference pair from the DDK or Open Watcom. Decode flags, object and page tables, DDB ordinal, header device/DDK values, and fixup counts. Record any format differences the two guest loaders care about.
- [ ] Make the decoder read the MZ pointer at `0x3c`, verify `LE`, and read all offsets in their specified address space. Validate ranges, one-based indices, page-map entries, the final fixup-page sentinel, entry bundles, and length-prefixed tables. Give it an optional object-base map to calculate the results of fixups independently of LLD.
- [ ] Use a minimal synthesized LE fixture with a text object, writable data object, and ordinal-1 entry. Confirm the decoder rejects a truncated object table, a fixup-page offset beyond the records, and an out-of-range target. Compare its reference output before using it on newly linked images. Keep Ruby optional for standalone acceptance. Use ordinary portable lit tooling for the core binary regressions.
- [ ] Assemble an i386 COFF DDB fixture with LLVM MC and verify the file-header machine and relocations with `llvm-readobj --file-headers --relocations`. Capture the existing `lld-link /VXD` failure with the actual arguments from the baseline test.

## 2. Add the COFF driver mode and the initial LE writer

**Files** — Modify `lld/COFF/Options.td`, `Config.h`, `Driver.cpp`, `Driver.h`, and `CMakeLists.txt`. Add `lld/COFF/VxD.cpp`, `lld/COFF/LEWriter.h`, and `lld/COFF/LEWriter.cpp`. Test in `lld/test/COFF/vxd-baseline.test` and `vxd-driver.test`.

- [ ] Add driver tests for x86 selection, conflicting machine options, normal PE output without `/VXD`, and diagnostics for incompatible PE-only controls. Cover output name, a missing input, and an unresolved symbol. Check that PE defaults and PE diagnostics remain unchanged.
- [ ] Parse the output kind before PE defaults are chosen. Reuse archive loading, symbol decoration, COMDAT selection, and the existing export-root and undefined-symbol passes. Give VxD mode its own final write path before PE resource conversion, import/export table generation, or PE entry-point inference can affect it. Avoid import-library side products and default CRT inference in this mode.
- [ ] Define the shared writer input in `LEWriter.h` as an image containing module metadata, ordered objects, object-relative entries, fixups, imports, and an optional version payload. Each object carries its flags, virtual size, initialized bytes, and alignment. Keep symbol names and diagnostics in the COFF adapter.
- [ ] Serialize a deterministic DOS stub and VxD LE header with the reference header size and byte order. Assign one-based object and page indices, build names and entry bundles, and write initialized pages and an empty fixup section for a relocation-free fixture. Finish offset and size checks before opening the final path, then commit it through the existing output-buffer mechanism.
- [ ] Make the baseline test green. Verify the minimal image through the decoder and compare its structural fields with the reference. Run the new driver tests and the COFF suite.

## 3. Lay out VxD objects, exports, and runtime metadata

**Files** — Modify `lld/COFF/VxD.cpp`, `LEWriter.h`, `LEWriter.cpp`, and `SymbolTable.cpp`. Extend the module-definition parser in `llvm/lib/Object/COFFModuleDefinition.cpp` and its public header only where the existing parser needs a VxD-specific mode. Add `lld/test/COFF/vxd-layout.test` and `vxd-def.test`.

- [ ] Test initialized text/rodata/data, writable zero-fill, mixed alignment, a non-page-sized final initialized page, an unreferenced COMDAT, and a DDB supplied by an archive member. Check section boundaries, the exact BSS zero bytes after simulated loading, and separated locked/pageable/init sections from the DDK fixture. Test duplicate ordinal 1, missing DDB, truncated DDB, and descriptor data outside a live initialized section.
- [ ] Preserve deterministic COFF section/chunk order and alignment. Translate DDK `SEGMENTS` declarations and referenced classes into LE permissions and residency. Keep code, initialized data, and zero-fill in objects with the permissions and lifetime of the reference format. Preserve real alignment gaps as zeros. Compare the page-map encoding for BSS and short final pages with the reference and Chicago’s loader.
- [ ] Extend module-definition parsing in VxD mode for the observed legacy forms, including `DESCRIPTION` and `SEGMENTS`. Map named or decorated DDB exports through the existing COFF resolution rules and root ordinal 1 before lazy archive extraction and GC. Keep explicit ordinal gaps and export names. Prevent CRT startup inference. Read the initialized Win95 DDB from link input at the resolved offset and emit the header device/DDK fields with the static or dynamic profile flags.
- [ ] Verify both static and dynamic byte layouts with an independent parser. Use reference fixtures to select flag values and valid DDB layouts. Add a test for conflicting `.def` and descriptor identity rather than silently picking one. [Microsoft DDK object and DDB rules](https://techshelps.github.io/MSDN/WIN95DDK/HTML/S2305.HTM)

## 4. Preserve relocations through load time

**Files** — Modify `lld/COFF/VxD.cpp` and `LEWriter.cpp`. Use the original bytes and relocation iteration in `lld/COFF/Chunks.h` and `Chunks.cpp` without running the PE `applyRelX86` pass on LE payloads. Add `lld/test/COFF/vxd-fixups.test` and `vxd-fixup-errors.test`.

- [ ] Start with a two-object fixture containing an absolute pointer to data, a table pointing to code, and a relative call into a different LE object. Include a same-object relative call, positive and negative addends, and a four-byte fixup starting at offset `0x0fff`. Test incorrect bounds, unsupported relocation types, and targets in discarded or non-loadable sections.
- [ ] Read COFF’s implicit addend from the original section bytes exactly once. Translate a section-backed `DIR32` to an LE 32-bit offset fixup. Resolve absolute constants at link time. Emit a self-relative fixup for cross-object `REL32`; apply same-object `REL32` at link time using `S + A - (P + 4)`. Ignore `ABSOLUTE` as a no-op. Give unresolved symbols and relocations such as `DIR32NB`, `SECTION`, and `SECREL` explicit diagnostics in loadable sections until a valid VxD interpretation is demonstrated. Handle or discard debug-only sections before loadable relocation processing.
- [ ] Sort fixups by logical page and source offset. Emit a record for each affected page for a cross-page source, with the appropriate signed source offset on the following page. Encode object-number and offset widths and addends from the published formats and measured references. Reject overflow and invalid locations with the input file, section, symbol, and relocation type. Check same-object calls and linked constants against the original COFF addends as well as the final LE bytes.
- [ ] Run the independent fixup simulation twice with different object bases. Make the code/data displacement change across objects and compare every patched pointer or displacement with the known addresses. Require the same fixture to produce a different cross-object displacement and the same-object displacement at both maps. [Microsoft COFF relocation definitions](https://learn.microsoft.com/en-us/windows/win32/debug/pe-format#type-indicators)

## 5. Add import records and optional version resources

**Files** — Modify `lld/COFF/VxD.cpp`, `Driver.cpp`, `LEWriter.cpp`, and the VxD module-definition handling. Reuse the `.res` reader from `llvm/include/llvm/Object/WindowsResource.h`. Add `lld/test/COFF/vxd-imports.test` and `vxd-version-resource.test`.

- [ ] Test one import by name and one by ordinal, repeated references to the same module/name, a valid signed addend, import table bounds, a duplicate local binding, and an undeclared external. Cover explicit local aliases and both absolute and relative uses where the LE loader supports them.
- [ ] Read module-definition imports before undefined-symbol resolution so declared references survive as explicit import targets. Accept the form `local_name=PROVIDER.Procedure` or `local_ordinal=PROVIDER.7` under `IMPORTS`. Use separate LE module and procedure tables and assign indices deterministically. Emit distinct name and ordinal target records, using the same verified source relocation and addend policy as internal fixups. Keep VxD `INT 20h` service references governed by their normal ABI.
- [ ] Compile a synthetic `VERSIONINFO` resource with `llvm-rc`. Read the selected version record and serialize the VxD resource wrapper at the file-relative header resource offset. Validate type, ordinal, flags, payload bounds, and duplicate inputs. Test that omitting the resource zeroes its fields and that a malformed version payload fails before output. [Microsoft’s VxD version resource layout](https://www.betaarchive.com/wiki/index.php/Microsoft_KB_Archive/201685)
- [ ] Decode both import records, simulate resolution using two known addresses, and compare the patched values. Compare resource bytes and version values against a known-good VxD. Record whether each guest loader resolves the conventional LE imports. The service-call fixture and these import tests measure distinct loader contracts.

## 6. Qualify a standalone VxD on both loaders

**Files** — Add `lld/test/COFF/Inputs/vxd-guest/` fixtures and document the build and acceptance commands in `lld/docs/vxd.rst`. Use Chicago’s existing `kernel/vxd/le_loader.c` and loader tests as consumer entry points.

- [ ] Create original test code with separate COFF objects for the descriptor, control routine, service table, and initialized and zero-filled data. Build the data and service code with Clang. Use a small LLVM MC control-entry fixture for the real register ABI. Make the service read real relocated pointers and return a known value. The test must fail if a required fixup is removed. Example link path:

  ```sh
  clang --target=i386-pc-windows-msvc -ffreestanding -fno-stack-protector -c service.c -o service.obj
  llvm-mc -triple=i386-pc-windows-msvc -filetype=obj ddb.s -o ddb.obj
  llvm-mc -triple=i386-pc-windows-msvc -filetype=obj control.s -o control.obj
  llvm-lib /OUT:services.lib service.obj
  lld-link /MACHINE:X86 /VXD /NODEFAULTLIB /DEF:sample.def /OUT:sample.vxd ddb.obj control.obj services.lib
  ```

  The static sample definition roots the descriptor before archive extraction:

  ```def
  LIBRARY SAMPLE
  EXETYPE DEV386
  SEGMENTS
    _LTEXT PRELOAD NONDISCARDABLE
    _LDATA PRELOAD NONDISCARDABLE
  EXPORTS
    SAMPLE_DDB @1
  ```

- [ ] Build with Ninja. On Chicago, load the image through the standalone VxD loader, record the DDB/control and data addresses, exercise initialization, and call the service. Repeat at a different allocation address and require the same service result and the expected adjusted pointers.
- [ ] Establish a pinned retail Windows 95 control first. On disposable guest media, exercise a static install through the normal configuration path and a dynamic load with a small `CreateFile`/`DeviceIoControl` caller. Verify that initialization, a real service response, and dynamic teardown are observable. Repeat the dynamic load with a different measured object placement, using a change in allocation order or an occupied range. Changing only the preferred base in the file does not establish loader relocation.
- [ ] Preserve exact tool, fixture, image and executable hashes, load addresses, and observable service results in the qualification record. Run headless with explicit `-display none`. Wait for guest markers and verify ownership and process cleanup. Keep generated receipts in the build tree and durable commands and findings in the repository. Do not add guest timeouts.

## 7. Build Chicago’s standalone VIP.386 and integrate the toolchain

**Files** — Update `lld/docs/vxd.rst`, `lld/docs/index.rst`, and the existing LLVM shared-build qualification documentation as needed. Coordinate Chicago build integration with its owning checkout rather than storing a forked consumer in LLVM.

- [ ] Inventory IPv4-driver inputs, service symbols, DDB definition, section classes, and any runtime dependency. Record the current source revision and Ninja entry points. Compile the current sources as i386 Windows COFF with Clang, assemble VxD helpers as COFF, use COFF-format static archives, and link with `/VXD /DEF:...`. Report compiler, assembler, linkage, or source mismatches at their original location.
- [ ] Compare the generated `VIP.386` object flags, DDB identity and ordinal, and fixup semantics with retail. Exercise driver initialization and a real IPv4 smoke test in Chicago. Use the synthetic driver as the retail loader contract unless the Chicago driver’s ABI and dependencies also support the retail environment. Document which retail and Chicago milestones actually ran.
- [ ] Run the complete COFF suite and selected Win95/WinCE, ELF, and existing DOS/MZ/NE controls. Build with Ninja and test the feature branch separately. Rebase the reviewed commits onto `metachicken`, push each commit, and incrementally build `lld` in the shared toolchain. Rerun the COFF-to-LE and ordinary PE smoke tests with the shared binary.
- [ ] Update #359 with compiler and image hashes, test and guest receipts, and any remaining loader limitation. Close it after the synthetic Chicago and retail tests and the standalone `VIP.386` milestone pass.

## Regression commands and checkpoints

Use the feature branch’s configured build tree under `/mnt/build/llvm/` and the maintained LLVM test runner.

```sh
ninja -C "$build" lld llvm-mc llvm-lib llvm-readobj llvm-objcopy llvm-objdump llvm-rc yaml2obj FileCheck
"$build/bin/llvm-lit" -sv lld/test/COFF/vxd-*.test
"$build/bin/llvm-lit" -sv lld/test/COFF
```

Require a focused failure before each implementation slice and a green run after it. Review the decoded outputs and guest evidence before each integration checkpoint. The fixtures, COFF output path, relocation handling, imports/resources, and consumer acceptance have independent review boundaries.
