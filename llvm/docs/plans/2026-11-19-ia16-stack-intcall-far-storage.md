# IA16 issues 319 and 320

## Decisions

Issue 320 retains the generic LLVM global-size verifier and the established
16-bit far offset/index ABI. Far allocation storage uses AS4 and source lvalues
cast back to their declared space. Segmented source GEPs do not promise LLVM
nowrap semantics. Near models and explicit near storage retain their widths.
Weak references use the same storage/source split only on IA16.

Issue 319 adds an explicit foreign-stack interrupt builtin, with a constant
vector, exact pre-INT SS:SP, packed far source/result/publisher addresses, and
an ascending word image. A per-invocation executable record on the suspended
real-mode kernel stack restores C after native IRET. No mutable static anchor
or hidden word appears in the handler-visible frame. A nonreturning handler
abandons this record; normal recursion needs no shared recovery pointer. The
optional publisher lets the runtime give nested C entries a safe stack floor.

The compiler owns the implementation. Existing ChickenDOS sources and its
waived assembly stub are not changed by these fixes. Detailed ABI and memory
ownership requirements are in IA16Interrupts.md; far storage is documented in
IA16FarPointerSemantics.md.

## Implementation and validation

1. Reproduce the full-bank failure with the unchanged shared compiler. Add
   dedicated IR tests, near/default/weakref controls and independent DOS byte
   acceptance. Keep the generic verifier regression unchanged.
2. Implement allocation storage and builder flag filtering. Independently
   review pointer arithmetic, weak reference redeclarations and folding paths.
3. Implement foreign-stack staging, trampoline, complete C register/segment
   restoration and result capture. Validate its precise byte/field offsets
   independently from the compiler-generated code.
4. Test vector/target/count diagnostics and all five frontend memory models.
   Run a real-mode independent NASM handler at O0/O2 in each model, including
   SP=0, nested entry, hardretn, a fresh call, returned CF/DF and cleared IF.
   Exercise the 386 full-GPR preservation path separately.
5. Run the maintained compiler regression batch and all DOS layout tests.
   Commit and push each reviewable fix, integrate by rebase, then update the
   shared compiler incrementally without changing its build configuration.
6. Recheck the shared compiler and runtime queries after publication. Preserve
   published runner SDKs; a new runner rollout is a separate consumer action.

Feature validation used a separate Ninja graph that compiled frontend objects
and linked against unchanged shared LLVM libraries read-only. This avoided a
second full LLVM build on the nearly full build volume. Its generated graph,
objects and logs are disposable; all implementation and fixture sources are
maintained in this repository.

The system Clang 23 host crashed in two unrelated frontend translation units
during candidate construction. Their logs were retained, and the candidate
was built consistently with the previously validated Clang 24 host instead.
No cause is assigned to those host crashes, and no compiler behavior was
suppressed to pass the IA16 acceptance tests.
