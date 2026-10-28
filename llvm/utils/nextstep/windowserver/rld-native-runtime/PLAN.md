# Native RLD Runtime Fixture Implementation Plan

**Goal:** Package the byte-identical runtime caller and original relocation module in a standalone object-only Ninja project, with an explicit, hash-checked native link plan.

**Architecture:** CMake declares the two cross-compiled objects and exposes a link target only when a plan is provided. Ruby verifies plan membership and hashes, invokes the specified compiler and canonical linker, records actual producers and inspects the resulting Mach-O and external relocation. The existing SDK fixture remains unchanged.

**Tech Stack:** CMake, Ninja, Ruby, Clang, llvm-nm, llvm-readobj and the existing Mach-O parser.

1. Copy the previously guest-tested caller without changing bytes; compile it and the existing relocation source using the original control flags. Check object Mach-O attributes and relocation without requiring a link plan.
2. Test valid and malformed link plans with real files and producer hashes; reject missing, changed or unlisted inputs and SDK startup/import archives before invoking the linker. Expose no native link target without an explicit plan.
3. Link only the plan's startup and ordered archives, with the canonical linker flags. Record compiler/linker identities, actual arguments, source/input hashes and output hash; invalidate stale results on failure.
4. Check native executables for code-defined RLD APIs and no fixed-VM load commands, and inspect module legacy attributes and helper relocation. Exercise negative tests and verify Ninja rebuilds after relevant changes. Guest execution remains a separate acceptance gate.
