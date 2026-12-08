# Design Proposal: First-Class 16-bit x86 Support in LLVM/Clang/lld

## Status
Draft RFC / design spec

## Executive summary

LLVM and Clang already have a `-m16` mode, but it is explicitly **not** a true 16-bit ABI. Today it is a `.code16gcc`-style compatibility mode: Clang still uses a 32-bit ABI and the assembler emits 16-bit-mode instruction encodings with prefixes to preserve 32-bit stack/layout assumptions. That is useful for Linux boot code and similar transition stubs, but it is not sufficient for “real” 16-bit targets such as DOS, ELKS, BIOS/firmware, or segmented embedded environments.

This proposal upgrades the X86 backend and the surrounding LLVM toolchain into a **first-class IA-16 toolchain** with:

- a real 16-bit C ABI,
- proper near/far (and later huge) pointer and call semantics,
- 16-bit stack frames and calling conventions,
- segment-aware code generation and relocation models,
- a staged linker/object-format story,
- and a practical libc/runtime strategy.

The key architectural choice is to treat **extended ELF32/i386 as the canonical LLVM internal object format** for IA-16, and to make native DOS/ELKS/etc. image production a later image-writer/linker-output concern rather than a blocker for backend work.

---

## 1. Problem statement

### 1.1 What exists today

Current Clang `-m16` support is documented as being “broadly similar” to `asm(".code16gcc")`. The generated code is still based on a 32-bit ABI; the assembler only emits code suitable for a CPU running in 16-bit mode, generally by using prefixes for 32-bit operations and addressing. GNU `as` documents `.code16gcc` the same way: it keeps call/return/stack behavior compatible with 32-bit GCC stack layouts rather than defining a true 16-bit ABI.

That means LLVM today lacks all of the important properties of a genuine 16-bit C/C++ target:

- default 16-bit pointer sizes where appropriate,
- distinct near vs far function/data pointers,
- 16-bit stack frames and varargs layout,
- far calls / far returns as ABI-visible operations,
- memory models like small/medium/compact/large/huge,
- segment-aware relocations and image construction.

### 1.2 Why this matters

A “proper” 16-bit x86 target needs to support the workload classes historically served by Watcom, Microsoft C, Turbo C, and GCC IA-16 style toolchains:

- boot sectors and firmware stubs,
- DOS `.COM` / `MZ` applications,
- ELKS userland and kernel code,
- ROMable/freestanding 8086/186/286 software,
- segmented 16-bit protected-mode or DOS-extender environments.

Those use cases need more than instruction encoding. They need an ABI, a relocation scheme, a linker model, a runtime model, and a libc story.

---

## 2. Design goals

### 2.1 Primary goals

1. **Make 16-bit x86 a first-class target ABI**, not a syntax/encoding mode.
2. **Support true segmented programming models** with near/far semantics.
3. **Preserve one shared X86 backend** rather than creating a separate unrelated backend.
4. **Stage the work** so that useful milestones arrive early.
5. **Keep LLVM-native object flow practical** by using extended ELF internally first.
6. **Enable both freestanding and hosted-ish environments** (DOS/ELKS/etc.).

### 2.2 Non-goals for the initial implementation

1. Perfect binary compatibility with every historical compiler ABI.
2. Native support for every legacy object format on day one.
3. Full C++ runtime, exceptions, unwinding, and shared libraries.
4. Huge-model pointer arithmetic in the MVP.
5. Mixed-memory-model LTO across incompatible modules.

---

## 3. Target model and ABI surface

## 3.1 New target identity

Introduce a first-class 16-bit x86 target variant in Clang/LLVM driver logic. The cleanest design is a new target-triple architecture such as `ia16` (or `x86_16`) while continuing to reuse the X86 backend implementation internally.

Examples:

- `ia16-none-elf`
- `ia16-pc-msdos`
- `ia16-unknown-elks`
- `ia16-pc-none`

Rationale:

- it allows a distinct data layout,
- avoids pretending the target is ordinary 32-bit x86,
- makes sysroot selection and libc packaging straightforward,
- avoids overloading the existing meaning of `-m16`.

### 3.2 `-m16` vs real IA-16 mode

Retain current `-m16` exactly as the existing `.code16gcc` compatibility mode.

Add a new first-class target path:

```text
clang --target=ia16-none-elf ...
```

This avoids breaking existing users while giving the new work a clean semantic boundary.

### 3.3 CPU subtargets

Support genuine 16-bit ISA subsets, not only “16-bit mode on a 386+”.

Initial subtarget families:

- `8086`
- `80186`
- `80286`
- `80386` in 16-bit mode
- `80486` in 16-bit mode

Subtarget consequences:

- 8086/186/286: no 32-bit general-register ops or 32-bit addressing forms.
- 386+: optional address/operand-size prefixed instructions are legal.

This lets the toolchain target both ELKS/8086 style systems and more modern DOS-extender style environments.

---

## 4. Memory models

Borrow the historical and widely understood memory-model structure used by 16-bit toolchains.

### 4.1 Supported models

#### Phase 1

- `tiny`
- `small`
- `medium`
- `compact`
- `large`

#### Phase 2

- `huge`

### 4.2 Semantics

| Model | Code pointers | Data pointers | Notes |
|---|---:|---:|---|
| tiny | near | near | single combined code/data segment; suitable for COM-like images |
| small | near | near | code and data each constrained to one segment |
| medium | far | near | far code, near data |
| compact | near | far | near code, far data |
| large | far | far | far code and far data |
| huge | far | huge | far code, normalized far/huge data pointers |

### 4.3 Command-line interface

Proposed front-end flag:

```text
-mmemory-model=tiny|small|medium|compact|large|huge
```

Compatibility aliases could be added later for historical spellings.

### 4.4 Language qualifiers and attributes

Add explicit qualifiers / attributes for overriding the default model in declarations:

- `__near`
- `__far`
- `__huge` (phase 2)

and/or standardized Clang spellings:

- `[[clang::near]]`
- `[[clang::far]]`
- `[[clang::huge]]`

These must work on:

- object pointers,
- function declarations,
- function pointer types,
- globals/statics,
- aggregate fields.

---

## 5. LLVM IR model

## 5.1 Address spaces as the semantic backbone

The most robust design is to use **target-defined address spaces** to model segmented pointer classes.

Suggested mapping:

- AS0: default data pointer space (size depends on memory model)
- AS1: default program/function pointer space (size depends on memory model)
- AS2: explicit near data
- AS3: explicit far data
- AS4: explicit huge data (phase 2)
- AS5: explicit near code
- AS6: explicit far code

This lets Clang express type qualifiers faithfully and gives the optimizer a visible distinction between near/far pointer domains.

## 5.2 Data layout

Each memory model gets a distinct `DataLayout`.

Examples conceptually:

- small: default object pointers 16-bit, default function pointers 16-bit
- medium: object pointers 16-bit, function pointers 32-bit
- compact: object pointers 32-bit, function pointers 16-bit
- large: object pointers 32-bit, function pointers 32-bit

This is one major reason a new real target identity is cleaner than trying to overload existing 32-bit x86.

## 5.3 Far pointer representation

A far pointer is represented logically as a segmented pair:

- offset: 16 bits
- segment: 16 bits

The backend ABI convention should use:

- `AX` = offset
- `DX` = segment

for scalar far-pointer returns, matching established 16-bit practice and existing IA-16 ELF examples.

## 5.4 Required target intrinsics / IR hooks

Some operations do not map cleanly to generic LLVM IR and should be modeled explicitly:

- far call
- far jump
- far return
- segment extraction / insertion
- normalization for huge pointers (phase 2)
- interrupt / BIOS-style calling conventions (future)

Introduce target intrinsics or target-specific pseudo-operations where necessary rather than forcing fragile integer casts.

---

## 6. C ABI proposal

## 6.1 Baseline integer and pointer rules

MVP ABI rules:

- `char`: 8 bits
- `short`: 16 bits
- `int`: 16 bits
- `long`: 32 bits
- near pointer: 16 bits
- far pointer: 32 bits (`segment:offset`)
- stack alignment: 2 bytes

## 6.2 Calling conventions

### Near `cdecl`

- arguments pushed right-to-left
- near return address on stack (2 bytes)
- caller cleans arguments
- function returns with `ret`

### Far `cdecl`

- arguments pushed right-to-left
- far return address on stack (4 bytes: IP + CS)
- caller cleans arguments
- function returns with `retf`

Later extensions may add `pascal`, `stdcall`, interrupt handlers, and vendor-compat modes.

## 6.3 Register return rules

Suggested MVP:

- 8-bit scalar: `AL`
- 16-bit scalar: `AX`
- 32-bit scalar: `DX:AX`
- near pointer: `AX`
- far pointer: `DX:AX`
- aggregate 1–2 bytes: `AX`
- aggregate 3–4 bytes: `DX:AX`
- larger aggregate: hidden sret pointer

## 6.4 Varargs

Varargs layout must be model-aware:

- near pointer arguments occupy 2 bytes
- far pointer arguments occupy 4 bytes
- near and far functions differ in return-address size and therefore in frame layout

Clang `va_list` lowering and backend frame lowering must both understand this explicitly.

---

## 7. Backend/codegen changes

## 7.1 Register selection and legal types

The backend must treat 16-bit GPRs as the natural scalar register class for IA-16.

- On 8086/186/286, 32-bit operations must be expanded or libcalls emitted.
- On 386+, 32-bit ops may be legalized natively when profitable and legal.

## 7.2 Frame lowering

`X86FrameLowering` needs a real IA-16 path.

It must understand:

- 16-bit `SP` / `BP`
- 2-byte vs 4-byte return-address sizes
- near vs far function prologues/epilogues
- segmented callee-save conventions
- varargs stack scanning

## 7.3 Call lowering

Call lowering must select one of:

- near direct call
- near indirect call
- far direct call
- far indirect call

based on the callee type / address space / function attributes.

Far calls/returns must be represented as target-specific pseudo-ops until final instruction selection.

## 7.4 Data access lowering for far pointers

This is the hardest codegen problem.

A far data pointer cannot be treated like a flat 32-bit address. To dereference it, the backend must materialize the segment half into a segment register and perform the data access with the correct segment override.

Proposed lowering discipline:

- keep near data in `DS`-relative form,
- keep stack in `SS`-relative form,
- use `ES` as the primary scratch segment register for far data accesses,
- model far-pointer dereference as a pseudo-instruction sequence that expands late.

Example lowering shape for a load through far pointer `p`:

1. load `offset(p)` to a GPR
2. load `segment(p)` to `ES`
3. emit memory op with `ES:` override

The exact temporary-register strategy should be encapsulated in target-specific pseudo instructions so register allocation and scheduling remain tractable.

## 7.5 Huge pointers (phase 2)

Huge pointers differ from ordinary far pointers because arithmetic normalizes across segment boundaries. That changes the semantics of:

- addition/subtraction,
- comparisons,
- pointer difference,
- loops over large arrays.

This should not block the initial near/far ABI; it should be added after the core segmented model is stable.

---

## 8. Object files, relocations, and linker strategy

## 8.1 Canonical LLVM object format: extended ELF32/i386

The most important design choice is:

> **Use ELF32/i386 plus IA-16-specific relocation extensions as the canonical LLVM internal object format.**

Why:

- LLVM MC already supports X86 object writing for ELF/COFF/Mach-O, not 16-bit-specific legacy formats.
- LLD today supports ELF, PE/COFF, Mach-O and WebAssembly; it does not have a native OMF/`MZ`/ELKS-a.out linker mode.
- Standard i386 ELF already has useful 16-bit relocations such as `R_386_16` and `R_386_PC16`.
- Existing IA-16 work has already shown how ELF can be extended for segmented addressing.

This lets backend work start without first building a full OMF or `MZ` linker.

## 8.2 Standard ELF relocations we can reuse immediately

Standard i386 ELF already defines at least:

- `R_386_16` = 16-bit absolute
- `R_386_PC16` = 16-bit PC-relative

These are sufficient for near code/data references inside a segment-aware layout.

## 8.3 Segmented ELF relocations needed for far pointers

Standard ELF is not enough for segmented far pointers and segment-base computations.

The most promising model is the `segelf`-style approach documented by H. Peter Anvin and summarized by TK Chia. That model introduces relocations such as:

- `R_386_SEG16`
- `R_386_SUB16`
- `R_386_SUB32`
- `R_386_SEGRELATIVE`

and models each symbol’s segment base using companion marker symbols/sections rather than the older “LMA != VMA” trick.

**Recommendation:** adopt a `segelf`-style relocation scheme as the canonical LLVM segmented-ELF model instead of inventing a third incompatible scheme.

## 8.4 Linker responsibilities

LLD/ELF needs new IA-16 responsibilities:

1. recognize the chosen IA-16 ELF relocation extensions,
2. understand segment-base companion sections/symbols,
3. layout output so memory-model constraints are enforced,
4. diagnose model violations (for example, a near call that crosses segments),
5. optionally support linker-script helpers for IA-16 segments,
6. preserve enough metadata for post-link image writers.

## 8.5 What should **not** block MVP

Native support for these should be deferred:

- OMF object files
- direct `MZ`-format linking inside lld
- ELKS `a.out` as a primary internal object format
- Watcom-style proprietary debug/object conventions

Those are useful targets, but they should not prevent an LLVM-native IA-16 backend from shipping.

---

## 9. Final executable/image formats

## 9.1 Staged output model

### Stage A: ELF first

Backend + assembler + linker produce:

- relocatable `elf32-i386` objects with IA-16 extensions,
- linked ELF executables or partially linked ELF images.

### Stage B: image writer / packager

A separate tool (or an extended `llvm-objcopy`) turns the linked ELF into:

- flat binary
- `.COM`
- DOS `MZ`
- ELKS executable image
- ROM image / firmware blob

This keeps the core linker work manageable.

## 9.2 Why this split is attractive

LLVM already documents raw `binary` and `ihex` as supported `llvm-objcopy` targets. So single-segment or ROM-style outputs can be supported early without first teaching lld a new object-file family.

## 9.3 Native legacy format support (optional future)

Only after ELF-based IA-16 is stable should LLVM consider:

- OMF readers/writers in MC,
- `lld` support for OMF,
- native `MZ` link mode,
- ELKS `a.out` reader/writer support.

These are worthwhile, but they are major toolchain projects in their own right.

---

## 10. libc, CRT, and runtime strategy

## 10.1 Principle

The libc strategy must be **separable from the backend MVP**.

A real 16-bit backend is useful even with no libc, provided we have:

- `compiler-rt` builtins,
- minimal `crt0` / startup objects,
- linker scripts / image writer support,
- a freestanding header story.

## 10.2 Recommended staged libc options

### Option A: freestanding MVP (recommended first)

Ship first with:

- `compiler-rt` integer helper builtins,
- `memcpy`/`memset`/`memcmp` minimal implementations,
- `crt0.o`, `crti.o`, `crtn.o`,
- no hosted promises beyond freestanding C.

This gives the backend a usable landing zone for boot code, ROM code, tests, and early bring-up.

### Option B: ELKS-targeted libc

The existing IA-16 ecosystem already pairs GCC IA-16 with `elks-libc`, and ELKS has completed a migration to GCC IA-16 for userland with its own libc. This makes ELKS a strong hosted target for early real-world validation.

Recommendation:

- provide an `ia16-unknown-elks` sysroot early,
- make segmented ELF + `segelf` the default for that target,
- use ELKS as an end-to-end CI target.

### Option C: DOS-targeted libc stack

The existing IA-16 build pipeline already builds **newlib**, **ELKS libc**, and **libi86** together. That suggests a pragmatic DOS story:

- use a C library base (newlib-derived or equivalent),
- add a `libi86`-style overlay for DOS/non-standard APIs (`conio`, interrupt wrappers, etc.),
- ship target-specific CRT and image-start files per output model.

Recommendation:

- for DOS, separate the problem into **ISO C base** + **DOS compatibility overlay**,
- do not force DOS extensions into the generic libc layer.

### Option D: LLVM libc (long-term exploratory)

LLVM-libc today is positioned for Linux, GPU, baremetal embedded, UEFI, and selected toolchain integrations; it is not currently a 16-bit segmented x86 libc. It may become useful later for selected freestanding/overlay components, but it should not be the foundation of phase-1 IA-16 hosted support.

## 10.3 C++ runtime position

Initial stance:

- support `-fno-exceptions -fno-rtti` freestanding C++ first,
- defer full `libc++abi`/unwinding/exceptions,
- defer segmented EH personality and unwinder support.

---

## 11. Driver and user-facing flags

Proposed driver interface:

```text
--target=ia16-none-elf
--target=ia16-pc-msdos
--target=ia16-unknown-elks

-mmemory-model=tiny|small|medium|compact|large|huge
-mcpu=8086|80186|80286|80386|80486
-mfardata / -mnear-data
-mfar-code / -mnear-code
-msegelf
-mimage-format=elf|binary|com|mz|elks
```

Compatibility modes could later add legacy spellings where useful.

---

## 12. LTO, optimizations, and middle-end constraints

## 12.1 Memory-model compatibility

LTO should reject or strictly constrain combinations of modules with incompatible defaults, for example:

- small + large
- near-code + far-code mismatches without explicit thunks
- differing far-pointer representations

## 12.2 Optimizer hazards

The optimizer must not assume:

- flat-address pointer arithmetic across all pointer types,
- equivalence of near/far pointers after integer casts,
- that pointer subtraction is uniformly meaningful across segments.

Address-space-aware alias analysis becomes critical.

## 12.3 Code-size sensitivity

Many IA-16 users care far more about code size than peak performance.

Add IA-16-specific tuning priorities:

- prefer 16-bit forms,
- avoid far calls unless semantically required,
- avoid unnecessary segment-register churn,
- add size-oriented lowering heuristics for pointer materialization.

---

## 13. Debug info and tools

## 13.1 Initial position

DWARF support does not need to block MVP, but LLVM tools must at least be able to:

- disassemble linked IA-16 ELF,
- display the custom relocations,
- understand symbol/section organization,
- decode far-call/far-return instructions correctly.

## 13.2 Later work

Later tasks include:

- segment-aware source locations,
- debugger display of far/huge pointers,
- unwind metadata for far frames,
- optional compatibility with existing DOS/ELKS debuggers.

---

## 14. Suggested implementation roadmap

## Phase 0: RFC + target skeleton

Deliverables:

- new `ia16` target identity in driver/frontend,
- new data-layout plumbing,
- freestanding `ia16-none-elf` skeleton target,
- minimal backend hooks.

## Phase 1: Near-only ABI MVP

Deliverables:

- tiny/small memory models,
- true 16-bit stack frames,
- near pointers only,
- near calls/returns,
- `R_386_16` / `R_386_PC16` support end-to-end,
- flat binary output via linked ELF + `llvm-objcopy`.

This phase is already enough for boot sectors, ROM code, BIOS-ish utilities, and many test cases.

## Phase 2: Segmented ABI core

Deliverables:

- medium/compact/large models,
- far code pointers and far function calls,
- far data pointers and dereference lowering,
- segmented ELF relocation extensions (`segelf`-style),
- lld/ELF support for those relocations,
- ELKS-target bring-up.

## Phase 3: Hosted targets and DOS story

Deliverables:

- CRT/sysroot packaging,
- ELKS libc integration,
- DOS C library base + `libi86`-style overlay,
- `MZ` / `.COM` image writer,
- interrupt-wrapper builtins and target headers.

## Phase 4: Compatibility and advanced features

Deliverables:

- huge model,
- optional vendor-compat ABI modes,
- OMF/native legacy object support if justified,
- C++ EH/unwinding,
- debugger polish.

---

## 15. Key design decisions

1. **Do not redefine current `-m16`.** Keep it as today’s `.code16gcc` compatibility mode.
2. **Create a real `ia16` target identity.**
3. **Use address spaces to model near/far semantics.**
4. **Use extended ELF/i386 as the canonical LLVM internal object format.**
5. **Teach lld/ELF IA-16 relocations before attempting native OMF/`MZ` link modes.**
6. **Start with freestanding + near-only, then add segmented models.**
7. **Treat libc and image-format support as layered deliverables, not prerequisites for the backend MVP.**

---

## 16. Answer to the “other object files / relocations / libc” question

Yes: libc and non-ELF outputs are core parts of the overall product, but they should be handled in **layers**.

- **Backend + Clang**: make IA-16 codegen real.
- **MC + ELF relocations**: make object emission/linkage segment-aware.
- **LLD/ELF**: add IA-16 relocation handling and memory-model-aware layout.
- **Image writer**: emit `binary`, `.COM`, `MZ`, ELKS, ROM images.
- **CRT/libc**: provide freestanding first, then ELKS and DOS stacks.
- **Legacy formats**: only then decide whether native OMF is worth the cost.

So yes, there is likely significant lld work, but **that lld work can be bounded** if the project standardizes first on segmented ELF instead of trying to solve OMF + `MZ` + DOS + ELKS all at once.

---

## 17. Recommendation

Approve the project with this staging rule:

> **MVP = real IA-16 ABI + near-only models + ELF objects + flat-binary output + freestanding runtime.**

Then grow into:

> **segmented ELF + lld support + ELKS target + DOS runtime/image formats.**

That is the shortest path to something genuinely better than today’s `-m16`, while still pointing toward a full 16-bit LLVM toolchain.

---

## References / source material consulted

1. Clang Users Manual: current `-m16` description.
2. GNU `as` documentation for `.code16` / `.code16gcc`.
3. LLVM Code Generator documentation: X86 object-format support in MC.
4. LLD documentation: currently supported linkers/object families.
5. Oracle x86 ELF relocation documentation: `R_386_16`, `R_386_PC16`.
6. TK Chia `build-ia16` README and `elf16-writeup.md`.
7. Open Watcom C/C++ User’s Guide: 16-bit memory models and calling/return conventions.
8. ELKS project and release notes.
9. LLVM-libc documentation.
10. llvm-objcopy documentation.
