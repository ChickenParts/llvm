# Original Mach RELEASE object build (2026-10-17)

The first build of the actual selected mk-108.1 RELEASE graph compiles **239 of
250 C inputs and one of three assembly inputs** without source rewriting.
Generated `ioconf.c` fails independently. This is partial object compilation,
not complete kernel compilation, link or boot acceptance.

## Selection and source integrity

`release-manifest.rb` verifies the previous original configuration-tool receipt,
all 73 generated output hashes and original generator input identities before
reading literal `CFILES`, `SFILES`, `OBJS`, and `IDENT` assignments. It does not
execute the historical Makefile. All 250 C and three assembly paths are present;
the additional selected `../fpsp/fpsp.o` is a separate generated object.
`locore.o`, generated `ioconf.o`, version and swap objects are additional link
inputs, not silently counted as CFILES successes.

The external CMake module provides `kernel-release-c-objects`,
`kernel-release-asm-objects`, and `kernel-release-ioconf-object` Ninja targets.
All 809 inventoried original inputs and the generated configuration hashes still
match. The include-layout directory contains links to actual original archive
directories, preserving the original RELEASE-relative `<../rpc/...>` lookup.
It introduces no replacement headers or modified staged copies.

## Build policy and results

Shared compiler: `cea88abe258490937e48481f2edda5f321d013a8`. Target MC68040,
O0, GNU89, common symbols, writable strings, no PIC/stack protector, and software
floating-point code generation. Kernel include search is limited to original
kernel headers, verified RELEASE outputs and compiler resource headers: no
fallback to a different SDK's Mach interfaces.

The explicit C flags are existing qualified modes:

```
-fgnu-lvalue-casts -fgnu-incomplete-extern-arrays
-fgnu-static-redecl -fnext-pointer-target-qualifier-compat
```

Bare-register assembly uses existing `-mllvm -m68k-register-prefix-optional`.
No new compiler option was implemented in this batch, and no shared LLVM rebuild
was needed. Genuine declaration/call diagnostics remain enabled.

The initial baseline compiles 192/250 C files. Cast-lvalue/incomplete-array modes
and faithful relative includes reach 233; static linkage and pointer-qualifier
modes reach 239. The build disables modern ordinary-function builtins. The
archived cc-31.1 `c-decl.c` registers explicit `__builtin_*` names; enabling
Clang's ordinary builtins instead supplies incorrect kernel `malloc`/memory
function prototypes and adds failures. That experiment does not repair the
original implicit `strcpy` declaration conflict, which remains recorded under
#187 in the selected profile.

Remaining C rules:

| Boundary | Failed objects | Tracking |
| --- | --- | --- |
| Escaped-hash macro definition | `kalloc.o`, `trap.o` | #185 |
| Missing MIG-generated include files | `mach_user_internal.o`, `kern_server_handler.o` | #97 |
| Declared-call/implicit-redeclaration contracts | `in_bootp.o`, `machdep.o`, `pmap.o`, `od.o`, `sd.o`, `st.o`, `vfs_syscalls.o` | #187 |
| Conditional bit-field lvalues, additional to its call failures | `pmap.o` | #184 |

Original `nextdbgasm.s` compiles. `next/libc.s` and `nextdev/monitor.s` fail at
expanded `link a6,\#0` entry macros (#185) after bare-register syntax is selected.
No post-preprocessing translation is performed. General locore/FPSP assembly
acceptance is not inferred from these three input attempts.

## Correction to configuration generation acceptance

The previous report establishes that the LLVM-built `config` tool executes and
emits RELEASE files, not that emitted C compiles. The new ioconf target exposes
invalid device entries such as `{ 0 0, ... }`. Original `dn()` returns global
`errbuf`; later `qu()` calls overwrite it while evaluating the same `fprintf`
argument list. The generator depends on an unspecified argument evaluation
order. A reduced native control prints invalid-looking driver text under Clang
and the expected driver string under GCC. Both orders are allowed C behavior;
this is not evidence of a standards-conforming Clang miscompile.

#186 tracks the policy decision and required historical target qualification.
The frozen generated file and original generator source remain unedited. A
future compiler compatibility mode or source change needs its own justified
scope; adding a comma to generated C would hide the actual cause.

## Reproduction and evidence

Use the existing kernel CMake project with:

```
-DNEXT_KERNEL_RELEASE_DIR=/mnt/build/llvm/next-kernel-generators-20261017/generated-release
-DNEXT_KERNEL_RELEASE_RECEIPT=/mnt/build/llvm/next-kernel-generators-20261017/RELEASE-RECEIPT.json
```

Set `NEXT_KERNEL_C_FLAGS` and `NEXT_KERNEL_ASM_FLAGS` to the explicit flags above.
Build directory: `/mnt/build/llvm/next-kernel-release-20261017/`.

```
ninja -C /mnt/build/llvm/next-kernel-release-20261017 -j 8 -k 0 \
  kernel-release-c-objects kernel-release-asm-objects kernel-release-ioconf-object
```

The aggregate is expected to fail at the recorded rules. `RESULT.json` records
actual object hashes, selected source paths and passing counts. `final-build.log`
contains the full C/ioconf attempt, `asm-qualified.log` the final assembly profile,
and `identity.log` the passing provenance checks. Reduced Ninja-controlled
reproductions and Clang/GCC evaluation-order comparison are in `repro-project/`,
`repros/`, and `repros.log`. Conditional C rejects while the C++ syntax control
passes; that control does not prove C extension semantics or runtime behavior.
Negative guard checks reject changed configuration bytes and path traversal.

Next: qualify original MIG output, address #184/#185, decide #186's historical
evaluation-order policy, and qualify #187's contracts. Target-ABI assembly
offsets, FPSP, remaining object/link stages and fresh kernel boot remain open.

## MIG follow-up

`NeXTSTEPMachMigAcceptance.md` records the subsequent original-MIG qualification.
The source-built NeXT generator clears the two missing-include rows above:
`mach_user_internal.o` and `kern_server_handler.o` now compile unchanged.
Current selected coverage is **241/250 C and 1/3 assembly**, with all 242 emitted
objects verified MC68040 Mach-O. The initial results/logs in this document are
preserved as the pre-MIG baseline. Current results and remaining failures are
in `/mnt/build/llvm/next-kernel-mig-20261017/RESULT.json` and aggregate-build.log.
