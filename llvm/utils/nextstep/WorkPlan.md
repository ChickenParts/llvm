# NeXT runtime and firmware implementation plan

The shared compiler baseline is metachicken 830f0598a30b. All generated files and builds
belong under /mnt/build/llvm; original NeXT sources and Makefiles remain read-only.
The shared toolchain is /mnt/build/llvm/metachicken-llvm.

1. Finish original Objective-C runtime acceptance under #93/#82. Maintain
   the frozen-selector and class-reference adapters validated in the
   original runtime. The SDK, C-shim, and original assembly nil-send controls
   already pass; class-name references require fixup before load methods run.
   Preserve frozen-selector validation and exact selector membership in the
   staged runtime adapter. Validate startup and the complete six-check fixture,
   then maintain the adapter through prepare-objc.rb with input fingerprints,
   negative metadata tests, provenance checks, and documented guest results.
2. Fix #96 in the M68k operand decoder. Normalize predecrement masks to the
   canonical MCInst representation while preserving assembler text and bytes. Add regression
   cases for mixed data/address masks and unchanged regular/postincrement forms.
   Validate separately with the existing private compiler build, integrate by
   rebase, and update the shared MC tools incrementally with Ninja.
3. Add an external CMake/Ninja project under llvm/utils/nextstep/firmware.
   Expose explicit source-root, SDK, and toolchain options. First reproduce the
   NeXTMach mk-108.1/stand boot/diagnostics manifests, libsa, version generation,
   assembly preprocessing, and fixed preload addresses. Attempt O0 compile and
   link targets; record actual blockers without claiming a working boot image.
4. Add NeXTROM RELEASE040 targets in that project. Separate native host config,
   S-record, and CRC tools from target firmware compilation. Generate assym
   constants from target layout evidence without executing a cross-built host
   binary. Preserve ROM size and output-format requirements. Report partial
   compilation distinctly from linked ROM or guest execution acceptance.

Each implementation is reviewed and tested before integration. Use rebasing,
never an unapproved merge or PR. Commit and immediately push each checkpoint.
Only tested compiler changes update the shared compiler; experiments cannot
reconfigure it. mlibc (#94) and Teratoma (#95) remain future tracking work.

## Acceptance checkpoint (2026-10-05)

- #96 is integrated as 830f0598a30b; the shared compiler and MC tools are updated.
  All 126 M68k MC/disassembler runs pass against the shared build.
- The original Objective-C scratch runtime passes all six checks in NeXTSTEP 3.1
  and exits with status 0. Frozen selector metadata and compiler-generated class
  references both require output-only adaptations; nil messaging already worked.
  Maintained adapter integration and a fresh guest run remain required for #93.
- The external firmware project configured and attempted actual O0 builds.
  The first attempts failed ten standalone object rules and fourteen RELEASE040
  rules; incremental retries with freestanding flags are in progress.
  The target-IR generator successfully extracted all 42 assym constants. Legacy
  assembly syntax, inline assembly, and C constructs prevent reaching link steps.
  There is no linked bootloader or ROM acceptance yet.

The maintained external project is now under llvm/utils/nextstep/firmware.
Its helper tests pass 12 checks (32 assertions); a fresh Ninja acceptance run
reproduces six standalone and twelve RELEASE040 failed object rules and
generates all 42 assym constants. No archive or image is linked. Logs and receipt:
/mnt/build/llvm/nextstep-bringup/firmware-maintained-20261005/.

The maintained original Objective-C adapter now passes the unchanged six-check
fixture and the separate +load class-send fixture in NeXTSTEP 3.1, both status 0.
The shared compiler built all 17 original runtime units; actual staged-validator
host tests and link-map checks also pass. Evidence: objc-93-maintained-20261005.
