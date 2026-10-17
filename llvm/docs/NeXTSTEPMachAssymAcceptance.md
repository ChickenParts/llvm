# Original Mach target-offset generation (2026-10-17)

This #97 stage builds and executes unchanged mk-108.1 `next/genassym.c` for
M68040, producing the original assembly offsets. It then reproduces the exact
original locore concatenation. Preprocessing that assembly remains blocked by
#185; no kernel link or fresh kernel boot is established.

## Original recipe and target build

`conf/Makefile.template` compiles genassym.c with COPTS_P (the selected original
includes, IDENT and KERNEL), links it as a userspace program, and executes it to
write assym.s. `conf/Makefile.NeXT` concatenates assym.s, next/locore.s and
next/scb.s into locore.c. These are genuine original generators; no source or
generated output is rewritten.

The external CMake/Ninja project adds `kernel-genassym-object` and
`kernel-genassym-target`. It compiles the original generator at M68040/O0 with
the existing selected kernel flags, original/generated kernel headers and
Clang resource headers. Original libc-34.1 headers provide stdio via an explicit
last include directory; no SDK Mach header fallback is used. Driver linking
uses retained SDK crt0/libsys_s. The generator is never executed on the host.

Reconfigure the existing selected RELEASE build:

```
cmake -G Ninja -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/next-kernel-release-20261017 \
  -DNEXT_KERNEL_LIBC_HEADERS=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include
ninja -C /mnt/build/llvm/next-kernel-release-20261017 kernel-genassym-target
```

Existing source, toolchain, RELEASE receipt and explicit compiler modes are as
recorded in `NeXTSTEPMachReleaseCompileAcceptance.md`. The generator object
verifies as MC68040 Mach-O relocatable; the linked program is an MC68040 Mach-O
executable. Shared compiler remains cea88abe2584; no LLVM rebuild was needed.

## Guest execution and output acceptance

The owned original guest receives the built executable and runs:

```
./genassym > assym.s
./genassym > assym-repeat.s
cmp assym.s assym-repeat.s
sync
```

Both generator runs and the comparison return zero. After sync/stop, read-only
UFS extraction confirms the executed binary matches the host-built binary.
The two output files are byte-identical, 1,564 bytes each. They contain 74
numeric outputs, including the conditional C-mode U_ARG assembly declaration.
The original output's preprocessor conditionals are retained verbatim.

- Generator SHA256:
  `080cd089bdf1f30743dcd4700374cdf69d3c8857e85d922c4f16494514e40550`.
- assym.s SHA256:
  `ca61da397ed0e8b6781c3a459aa97b14536c56934f050a18e921d6fbdbf5086d`.

An additional Clang target record-layout dump checks **54 generated offsets and
sizes**, covering register/exception frames, PCB, process, VM counters, user
structures and thread fields. All agree, including R_PC=70, SIZEOF_PCB=420,
THREAD_PCB=40, THREAD_AST=260 and U_ERROR=100. This checks guest execution,
formatting and the compiler's target layouts against each other; it is not an
independent historical-compiler comparison or a full kernel runtime proof.
The other numeric outputs include constants and bit indices, not all covered
by the record-layout comparison.

The output root contains assym.s, assym-repeat.s and receipt.json. The receipt
pins the executed binary, all **107 compiler dependency inputs**, three original
source/Makefile recipes, RELEASE receipt and repeated output hashes. Enable
consumption explicitly:

```
cmake -G Ninja -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/next-kernel-release-20261017 \
  -DNEXT_KERNEL_ASSYM_DIR=/mnt/build/llvm/next-kernel-assym-20261017/guest-output
ninja -C /mnt/build/llvm/next-kernel-release-20261017 \
  kernel-assym-identity kernel-locore-input
```

The verifier runs after the current target generator build and requires the
receipt's dependency set to match the current compiler depfile exactly. Changed
compile inputs, recipes, binary, configuration or output bytes are rejected.
Generated outputs must resolve inside the generated root. Its copy
step rejects destinations inside the source/generated input roots and symlink
destinations. Negative controls confirm changed output bytes and both unsafe
copy cases fail without changing original inputs. Additional negative controls
reject a truncated dependency receipt and an output symlink escaping the root.

`kernel-locore-input` produces exactly the original concatenation, **49,445
bytes**, checked byte-for-byte against assym.s + next/locore.s + next/scb.s.
That successful input preparation does not imply assembly acceptance.

## Remaining assembly boundary

```
ninja -C /mnt/build/llvm/next-kernel-release-20261017 kernel-locore-object
```

This intentionally exposes the next boundary. The faithful original C-mode
preprocessing step rejects nine escaped-hash macro definitions: one in
next/cframe.h, one in next/spl.h and seven in the locore source. These extend
the already tracked #185 compatibility gap; no duplicate issue is needed.
No escaped-hash replacement, post-preprocessing translation or original-source
patch is performed. locore.o is not produced, and MC assembly is not reached.

Selected ordinary-object coverage remains **241/250 C and 1/3 assembly** from
the previous MIG stage. #184–#187, other MIG recipes, FPSP, remaining link stages,
MH_PRELOAD kernel linking and fresh kernel boot remain open. The guest still
executes retained mk-108.28 rather than a newly linked mk-108.1 kernel.

Evidence: `/mnt/build/llvm/next-kernel-assym-20261017/` contains RESULT.json,
guest-output/receipt.json, build.log, target-layouts-complete.log,
layout-comparison.json, object-headers.log, locore-input.log, locore-build.log,
negative-guards.log and final-verification.log. launch.json and console.log pin
the owned original guest run; its shared run directory retains
assym-run-status.png. The guest was synced/stopped, and its temporary raw
extraction copy was removed after hashes were recorded. Base disk, ROM, QEMU,
shared compiler and original source inputs are unchanged.
