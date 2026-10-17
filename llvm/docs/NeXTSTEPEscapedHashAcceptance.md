# Original GNU escaped-hash qualification (#185, 2026-10-17)

The approved default-off `-fgnu-escaped-hash` mode reproduces the archived GNU
CPP's literal-hash escape in macro replacement lists. Original cc-31.1
cc/cccp.c:3184–3188 removes the backslash immediately before `#` while retaining
that hash as a literal. This is preprocessing behavior, not an assembler escape.
Normal compilation and ordinary `#`/`##` behavior remain unchanged.

The driver and cc1 support the positive and negative flags with last-option
selection. Only logical `\#` in object/function replacement lists is normalized;
quoted strings/characters, separated backslashes and `%:` digraphs stay on their
ordinary paths. Function-like literal hashes cannot become stringification.
Adjacent remaining hashes retain their normal stringify/paste semantics, even
across line splices. Object macros retain ordinary literal-hash token identity.
PCH serialization round-trips both forms; incompatible mode loading is rejected.

## Feature verification

Luna xhigh implemented the compiler and tests. Separate spec and quality reviews
identified digraph/token-identity and split-token splice coverage gaps. The
interior-splice regression caught a real shortened-token spelling bug, which was
fixed before acceptance; anchored checks reject duplicate hashes. The final
focused batch has **7 passing tests** (Driver, Preprocessor and PCH), including
trigraph/splice handling with its expected warning retained.

The isolated compiler build and follow-up one-file rebuild pass. The wider
Preprocessor + new Driver/PCH + existing M68k link encoding batch has **405 pass,
11 unsupported, no failures**. The unchanged default preprocessing controls,
explicit disable/last-option selection, normal stringification/pasting, malformed
input and literal preservation are tested. No general traditional-CPP mode or
MC parsing relaxation was introduced.

Independent encoding acceptance preprocesses an entry macro into `link a6,#0`
and confirms the ordinary instruction's bytes **4e 56 00 00**. Default CPP still
retains the escape in assembler mode; raw `\#` and malformed MC operands still
fail. No opcode, source or post-preprocessing output is injected or rewritten.

## Unchanged kernel consumers

Feature toolchain: `/mnt/build/llvm/ce-arm-validation-20261011`.
Consumer build: `/mnt/build/llvm/issue185-kernel-20261017`.

Use the existing external kernel CMake/Ninja configuration with:

```
-DNEXT_KERNEL_C_FLAGS="-fgnu-lvalue-casts -fgnu-incomplete-extern-arrays -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-escaped-hash"
-DNEXT_KERNEL_ASM_FLAGS="-fgnu-escaped-hash -mllvm -m68k-register-prefix-optional"
```

The two C consumers `kalloc.o`/`trap.o` and assembly consumers `libc.o`/`monitor.o`
now compile unchanged. A fresh guest run qualifies all three original MIG
recipes and two original genassym runs plus their comparison: six zero statuses.
Transferred binaries/streams match host bytes, repeated offsets match, the
original renaming-header recipe matches its archived output, and all 64 MIG
outputs remain unmodified. Receipts pin the current compiler and 107 offset
compile dependencies. The 809 original kernel inputs, 160 MIG/libc inputs and
73 original RELEASE files retain their hashes.

The selected object graph now compiles **243/250 C and 3/3 assembly**, with all
**246 emitted objects** verified MC68040 Mach-O relocatable. The seven remaining
C rules are the previously isolated #184/#187 contracts; ioconf still fails #186.
No diagnostic relaxation or source adapter hides those failures.

The exact original assym.s + locore.s + scb.s concatenation remains intact.
Although named locore.c by its original recipe, it contains assembly. The
modern overlay now selects `assembler-with-cpp` and the explicit assembly flags
for its preprocessing. Clang's existing assembly mode supports punctuation
concatenation that is invalid C token pasting. C/Objective-C preprocessing keeps
its strict diagnostics. This avoids adding a second compatibility mode or
modifying assembly text.

locore preprocessing now succeeds and reaches native MC assembly. Remaining
operand forms are a separate backend boundary; locore.o is not produced. This
checkpoint does not establish FPSP completion, kernel linking or fresh kernel
boot. The generator guest still executes retained mk-108.28, not a source-built
mk-108.1 kernel.

## Evidence and integration

Evidence: `/mnt/build/llvm/issue185-escaped-hash-20261017/` contains BASELINE.json,
compiler-build.log, compiler-followup-build.log, lit-initial.log,
lit-preprocessor-suite-final.log, FRAME-RESULT.json, frame-encoding.log,
consumer-feature-final.log, aggregate.log, locore-final.log, RESULT.json,
guest-output/receipt.json and mig-generated/receipt.json. Original failed
controls are retained; later logs identify corrected test/implementation states.
The owned guest status screenshot records all six successful commands. It was
synced/stopped, and its temporary raw extraction image was removed afterward.

Compiler changes are qualified in isolation before canonical integration.
Shared-toolchain publication and final source revision are recorded in the
follow-up below; the historical feature result is independently preserved.

## Shared-toolchain publication

Compiler commit `57c4beaf18d5802fb148f91c8b1cd40135129167` is pushed on
`metachicken`. The clean shared source was rebased to that revision and the
maintained compiler/tool targets rebuilt incrementally (915 Ninja steps).
`/mnt/build/llvm/metachicken-llvm/bin/clang` reports that revision and has SHA256
`b6c245622eb896c01d192af55033fd515cfb9c0067e60bdb456620f3e3b12e83`.

The shared Preprocessor/new Driver/PCH/existing M68k encoding test batch passes:
**406 passed, 10 unsupported, no failures**. The additional supported test reflects
the shared build's target configuration. The independent macro and ordinary LINK
encodings both remain `4e560000`; default CPP and malformed/raw MC rejection
controls pass. Maintained `builtins-ia16-none-elf` and
`builtins-m68k-next-nextstep` Ninja targets also complete successfully.

A fresh consumer build at `/mnt/build/llvm/issue185-shared-kernel-20261017`
compiles unchanged `kalloc.o`, `trap.o`, `libc.o` and `monitor.o` with the shared
compiler. All four are verified MC68040 Mach-O relocatable objects. This smoke
check does not consume or relabel the feature compiler's MIG/assym receipts.

Shared evidence is `shared-build.log`, `lit-shared-final.log`,
`shared-builtins.log`, `shared-consumer-{configure,build}.log`,
`shared-object-headers.log` and `shared-acceptance/FRAME-RESULT.json` under the
evidence root above. #185's preprocessing boundary is cleared. Remaining native
Mach locore forms are tracked separately in #188; kernel linking/boot and the
previously documented C/configuration issues remain open.
