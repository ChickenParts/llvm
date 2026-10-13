# NeXT source integrity and acceptance plan

Original NeXT source must reach the compiler unchanged. Keeping the archive
read-only while rewriting staged copies does not satisfy this requirement.
The user requested an audit and rollback on 2026-10-13. Earlier adapter-based
build and guest results are historical experiments, not acceptance of the
original sources. See [SourceIntegrityAudit.md](SourceIntegrityAudit.md).

1. Remove source rewriting from the original-library, firmware, and WindowServer
   build paths. Remove injected runtime diagnostics, assembly translations,
   replacement headers, and semantic compatibility shims. Reject obsolete
   transformation options so old build caches cannot silently enable them.
2. Retain external CMake/Ninja configuration and original Makefile generators.
   Verify staged consumer files against their original inputs byte for byte.
   The sole authorized source-edit exception is adding the Git hash alongside
   the original build number in version strings; record its exact scope.
3. Attempt original-source builds with Ninja and record actual compiler and
   SDK/runtime errors. Fix compiler deficiencies in LLVM, Clang, MC, or LLD.
   Report genuine source defects or version mismatches without changing sources.
4. Correct issue and documentation claims based on modified consumer sources.
   Preserve native compiler fixes and their independent regression tests.
   Repeat guest acceptance only after source identity and build provenance pass.

Artifacts and isolated builds belong under `/mnt/build/llvm/`. The shared
toolchain is `/mnt/build/llvm/metachicken-llvm`; update it incrementally only
after tested compiler changes are integrated. Preserve unrelated work and
existing guest evidence. Integrate by rebasing, commit and push each checkpoint;
do not create an unrequested PR or merge.

Original libc remains the selected runtime. mlibc (#94) and Teratoma (#95) are
future work. Source integrity does not establish SDK ABI compatibility or a
working WindowServer, desktop, bootloader, or ROM.
