# NeXT runtime and firmware implementation plan

The active baseline is metachicken 6ba9afdaa6af. All generated files and builds
belong under /mnt/build/llvm; original NeXT sources and Makefiles remain read-only.
The shared toolchain is /mnt/build/llvm/metachicken-llvm.

1. Finish original Objective-C runtime acceptance under #93/#82. Compare the
   SDK-only and C-shim nil-send controls with the original assembly dispatcher;
   inspect actual linked call/branch bytes and relocations before changing code.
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
