# Yolk Objective-C ABI v1 — compiler/runtime contract

**Status: proposed ABI, native code emitter not implemented yet.**
Tracking: [ChickenParts/llvm #305](https://github.com/ChickenParts/llvm/issues/305).
This document describes the ABI to implement, not an existing passing compiler
or a claim of guest qualification.

## Scope

The opt-in Clang spelling is `-fobjc-runtime=yolk-1.0` (`yolk` defaults to
1.0). `ObjCRuntime::Yolk` is a **distinct** runtime kind, neither an alias of
GCC/GNUstep/ObjFW nor part of the NeXT/Apple family. No Foundation, libobjc,
GNUstep or OS-level dynamic loader is required for the freestanding kernel.

Only x86-64 freestanding code generation is in scope for the initial verified
implementation. The target CPU's C psABI determines argument/aggregate return
classification. AArch64 and RISC-V acceptance requires independent target
verification; the existing Yolk C recovery kernel must remain buildable.

## Draft v1 metadata schema (64-bit ELF)

Every emitted module has a versioned descriptor with a Yolk-only magic number
`0x594f4c4b` (ASCII `YOLK`), ABI major/minor, and explicit counts/pointers to:

- class descriptions: stable class name, immediate superclass name or null,
  compiler-calculated **instance size and alignment**, and bounded lists of
  methods and ivars
- method descriptions: canonical selector spelling, Objective-C type encoding,
  signature compatibility digest, and an exactly typed function pointer
- ivar descriptions: name, type encoding, compiler-calculated offset, width,
  alignment, and ownership flags
- selector references: one writable per-use-site slot that is filled with the
  **canonical interned SEL** before the first Objective-C method executes

The linker gathers descriptors in Yolk-specific ELF sections; proposed names
are `.yolk.objc.module`, `.yolk.objc.class`, `.yolk.objc.ivar`, and
`.yolk.objc.selref`. The final schema should be represented in a checked
C-compatible header shared by Clang and the freestanding runtime, with
`static_assert` offsets in both compiler tests and runtime tests, before
claiming ABI v1 complete.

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

Proposed native runtime hooks (names reserved for design, **not implemented**):

```c
int yolk_objc_register_image_v1(const void *image, size_t size);
int yolk_objc_finalize_images_v1(void);
void *yolk_objc_get_class_v1(const char *name);
void *yolk_objc_resolve_v1(void *receiver, void *canonical_sel,
                            unsigned long signature_id);
void *yolk_objc_resolve_super_v1(void *receiver, void *lexical_super,
                                  void *canonical_sel,
                                  unsigned long signature_id);
```

The two `resolve` hooks return an opaque method address (or trap on invalid
dispatch), not a fabricated universal variadic IMP. Clang itself calls the
method through its **correct function type** using the target C ABI, preserving
XMM args, stack args, varargs AL metadata and small/hidden-sret results.
Missing or mismatched selectors fail closed. For `nil` receivers, Clang must
lower each supported return ABI to a typed zero value; unsupported aggregate
or nontrivial results are diagnosed rather than calling a fake no-op.

The kernel disables SIMD/x87 in early boot until CPU FPU state ownership is
qualified. Host-only floating-point IR does not grant guest-FPU safety.

## Ownership, safety and integration

Manual strong ownership is the first execution gate; weak/ARC/blocks follow as
compiler/runtime features. Retain/release, exact object layout, subclass
finalization, publication pins and rollback must be tested together. No
Objective-C object pointer is transferred across the microkernel's public IPC
ABI; its syscall, capability and endpoint handle layout remains C-compatible.

## Required compiler tests

1. Driver and `cc1` select `yolk-1.0` explicitly; invalid revisions are
   errors. None of GCC, Apple, NeXT and other runtime spellings change.
2. Syntax-only code parses root class, subclass, ivars, methods and `super`.
   Until native IRGen is implemented, codegen **fails explicitly** instead of
   generating foreign metadata or silently aliasing any other runtime.
3. Once the emitter lands, FileCheck and target object inspection confirm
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
