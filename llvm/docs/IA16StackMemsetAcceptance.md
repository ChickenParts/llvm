# IA16 stack aggregate memset acceptance (#114)

Compiler commit 5285abcc75fa on metachicken preserves SS when a memset's
otherwise generic destination traces directly through AS2/AS0 casts, bitcasts
and GEPs to a stack-address-space alloca. It requires equal pointer widths,
retains ordinary near DS memset behavior, and uses the existing SS-relative
byte-store expansion. Other address spaces and uncertain provenance are not
reclassified.

Validation on 2026-10-10:

- Separate rebuilt llc: exact frontend reproducer at O0/O1/Oz, zero/nonzero
  fills, GEP, volatile and ordinary near-pointer controls pass FileCheck.
- Private DS != SS guest reproduces the previous failure (exit 35) and passes
  with the fixed backend (exit 33), preserving the DS sentinel and checking
  ordinary near memset. The frontend binary was unchanged for this comparison.
- Shared Ninja rebuild of clang/llc/llvm-mc/llvm-objdump completed incrementally.
  All 545 selected M68k, Mach-O, NeXTSTEP driver and IA16 regression tests pass,
  including the new end-to-end frontend test at O0/O1/Oz.
- The maintained stack-aggregate runtime fixture passes through normal shared
  Clang compilation and through its separate frontend/llc lane, both exit 33.
- A new immutable handoff was built through maintained Ninja install targets,
  including compiler-rt builtins and Clang resource headers. Its relocated
  resource-header probe and normal installed-Clang guest pass. No published
  older prefix was modified.

Consumer configuration:

```
export LLVM_IA16_ROOT=/mnt/build/llvm/handoffs/ia16-5285abcc75fa-20261010
```

The handoff manifest records source revision
5285abcc75fa551541e4e6e7b1dd023613bc1f8c. Its SHA-256 is
`3dc7f528df669ed64c3937f1d1e2e5db7eece4d5bfb32965d7146a8fb47858c7`.
Shared evidence is under `/mnt/build/llvm/issue114-shared-acceptance-20261010`;
installed evidence is under `/mnt/build/llvm/issue114-installed-acceptance-20261010`.
The checked-in fixture is `llvm/utils/ia16/stack-aggregate-init-runtime`.
This accepts the compiler defect and minimized ABI/runtime fixture; it does
not claim complete ChickenDOS cross-volume application acceptance.

A bounded no-tools Patty review of the #114, #115 and #116 patch snapshots
reported no concrete correctness findings. It cost $0.00681 from the separately
authorized $0.25 batch allowance. Native tests and guest evidence above are the
acceptance checks; the model review is supplementary.
