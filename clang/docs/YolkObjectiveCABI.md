# Yolk Objective-C ABI v1 — compiler/runtime contract

Clang implements this opt-in ABI for little-endian LP64 ELF on x86-64,
AArch64, and RISC-V (`lp64d` and `lp64`). Track the ABI and kernel contract in
[ChickenParts/llvm #305](https://github.com/ChickenParts/llvm/issues/305) and
the cross-target extension in [ChickenParts/llvm #483](https://github.com/ChickenParts/llvm/issues/483).

## Scope

The opt-in Clang spelling is `-fobjc-runtime=yolk-1.0` (`yolk` defaults to
1.0). `ObjCRuntime::Yolk` is a **distinct** runtime kind, neither an alias of
GCC/GNUstep/ObjFW nor part of the NeXT/Apple family. No Foundation, libobjc,
GNUstep or OS-level dynamic loader is required for the freestanding kernel.

The target CPU's C psABI determines argument and aggregate return
classification. On RISC-V, `lp64d` and `lp64` are supported; `lp64f` and other
ABI variants are rejected. Floating-point-free kernel builds are supported
with AArch64 `-mgeneral-regs-only` and RISC-V `-march=rv64imac -mabi=lp64`.
The versioned metadata, section names, selector/type encodings, and
`yolk_objc_*_v1` hook signatures remain identical across all supported
targets.

## v1 metadata schema (64-bit ELF)

Every emitted module has a versioned descriptor with a Yolk-only magic number
`0x4b4c4f59` (ASCII `YOLK`), ABI major/minor, and explicit counts/pointers to:

- class descriptions: stable class name, immediate superclass name or null,
  compiler-calculated **instance size and alignment**, and bounded lists of
  methods and ivars
- method descriptions: canonical selector spelling, Objective-C type encoding,
  signature compatibility digest, and an exactly typed function pointer
- ivar descriptions: name, type encoding, compiler-calculated offset, width,
  alignment, and ownership flags
- selector references: one writable per-use-site slot that is filled with the
  **canonical interned SEL** before the first Objective-C method executes

Clang emits module descriptors in `.yolk.objc.module`, with pointers to
class descriptors in `.yolk.objc.class`, method and ivar arrays in
`.yolk.objc.methods` and `.yolk.objc.ivars`, and writable selector cells in
`.yolk.objc.selref`. The linker retains the module descriptors and defines
their bounds for the loader. Each module references class descriptors and
selector cells through pointer tables in `.yolk.objc.classrefs` and
`.yolk.objc.selectorrefs`. The record layouts and hook prototypes are defined
in [YolkObjCABI.h](../include/clang/Basic/YolkObjCABI.h).

Clang must not emit `__objc_exec_class`, GNU selector structures,
`objc_msg_lookup`, or Apple `objc_msgSend` for Yolk mode. Existence of a
native selector table cannot be inferred from source strings: emitted IR/ELF
and relocations must be inspected.

The object header's first word is a runtime class pointer (`isa`), but only
**compiler-defined** ivar offsets may be used after that. The runtime must
validate metadata and publication state before returning class pointers or
allowing allocation; no C code may cast native metadata to a foreign layout.

## Initialization and message dispatch

At controlled single-CPU early boot, before any Objective-C method invocation,
the loader validates every descriptor's magic, version, count, alignment,
signature and bounds; resolves superclass references; rejects duplicate class
names, unresolved parents and cycles; interns selectors; then atomically marks
the complete class forest available. There is no partial-publication fallback.

Compiler-generated class lookups and sends call these runtime hooks. The
kernel loads the module descriptors before calling compiler-generated code.

```c
void *yolk_objc_get_class_v1(const char *class_name);
void *yolk_objc_get_metaclass_v1(const char *class_name);
void *yolk_objc_resolve_v1(void *receiver, void *canonical_selector,
                          const char *type_encoding, uint64_t signature_hash);
void *yolk_objc_resolve_super_v1(void *receiver, void *lexical_super_class,
                                void *canonical_selector,
                                const char *type_encoding,
                                uint64_t signature_hash);
```

The two `resolve` hooks return an opaque method address (or trap on invalid
dispatch), not a fabricated universal variadic IMP. Clang itself calls the
method through its **correct function type** using the target C ABI, preserving
floating-point arguments, stack arguments, and register/hidden-sret aggregate
results. The x86-64 target also preserves the variadic AL metadata.
The resolver checks the full method encoding and its hash. For `super`,
Clang looks up the lexical parent class or metaclass and passes it to the
resolver. Ordinary sends to `nil` skip the resolver and produce a zero value
of the actual IR result type or zero-initialize the aggregate result. The
message call itself uses the target's ordinary C ABI lowering for stack
arguments, register aggregates, indirect returns, and AArch64 homogeneous
floating-point aggregates; RISC-V uses its target ABI's hidden result pointer.

C and C++ unwinding use the target's ordinary C and C++ personality
functions. Objective-C exception constructs such as `@throw` produce a
diagnostic in this ABI version.

The kernel disables SIMD/x87 in early boot until CPU FPU state ownership is
qualified. Host-only floating-point IR does not grant guest-FPU safety.

## Ownership, safety and integration

The desktop toolkit extensions are specified in
[Yolk desktop Objective-C extensions](superpowers/specs/2026-12-24-yolk-desktop-objc-design.md).
The base module record remains 48 bytes. Modules using new features set
feature bits and associate versioned metadata records through
`.yolk.objc.extension`, which the linker must retain alongside the base module
records. The runtime may reject features independently before publication.
Modules with no extension features retain the original flags-zero contract.

Manual strong ownership is the first execution gate; weak/ARC remain future
compiler/runtime features. Retain/release, exact object layout, subclass
finalization, publication pins and rollback must be tested together. No
Objective-C object pointer is transferred across the microkernel's public IPC
ABI; its syscall, capability and endpoint handle layout remains C-compatible.

## Required compiler tests

1. Driver and `cc1` select `yolk-1.0` explicitly; invalid revisions are
   errors. None of GCC, Apple, NeXT and other runtime spellings change.
2. Syntax-only code parses root class, subclass, ivars, methods and `super`.
   Unsupported targets and runtime features diagnose explicitly.
3. FileCheck and target object inspection confirm
   Yolk-only versioned descriptors, method types, selector references,
   instance size/alignment, superclass relocation and no foreign symbols.
4. Guest validation uses real compiler-built methods and a pinned Clang SHA,
   with the reusable Yolk class-layout, selector, 10-argument, variadic,
   aggregate, ownership and 1-/4-vCPU QEMU oracles.
5. Independently re-run C recovery and current full-userspace Gate0–6; early
   kernel boot is not equivalent to full userspace or AP concurrency.

The older adapter is archived at
`ChickenParts/Yolk:archive/objc-gnu-prototype-20261110` **only for extracting
runtime-independent test cases**. It is not a runtime base for this ABI.
