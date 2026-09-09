# ChickenPXE IA-16 memory intrinsic regression

Baseline: installed compiler 65318a9ef5e8284e7d0db83ea35b85d84d63ec7d.
A GNU C23 aggregate assignment in ChickenPXE's TFTP session initializer emits
llvm.memset of 216 bytes under -Oz. X86SelectionDAGInfo selected REP_STOSB_32,
including copies from CX to ECX and DX to EDI, then crashed in copyPhysReg.
Memcpy has the same unsupported 32/64-bit-only REP path.

Use the existing target-independent memory expansion for 16-bit targets, which
emits legal scalar accesses or ABI-correct memset/memcpy calls. Do not alter the
application's aggregate initializer. Adding optimized IA-16 string lowering
later requires matching 16-bit instruction patterns and correct segment handling.

Verification on September 8, 2026:
- New mem-intrinsics-no-rep32.ll: baseline llc crashes, repaired llc passes FileCheck.
- Repaired IA-16 output passes -verify-machineinstrs.
- Full ChickenPXE TFTP IR that crashed now emits an object.
- x86_64 still emits REP STOSB and REP MOVSB for the fixture.

Local validation tools live in /mnt/build/chickenpxe-llvm-tools. They were built
by compiling X86SelectionDAGInfo.cpp at this baseline with the original build's
compile command, replacing that object in a private copy of LLVMX86CodeGen.a,
and relinking clang/llc against the unchanged baseline archives. Original build
outputs were not modified. This is focused validation, not a full release gate.
