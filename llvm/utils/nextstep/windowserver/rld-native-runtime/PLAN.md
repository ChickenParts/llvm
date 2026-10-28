# Native RLD Runtime Fixture Implementation Plan

**Goal:** Package the byte-identical runtime caller and original relocation module in a standalone object-only Ninja project, with an explicit, hash-checked native link plan.

**Architecture:** CMake declares the two cross-compiled objects and exposes a link target only when a plan is provided. Ruby verifies plan membership and hashes, invokes the specified compiler and canonical linker, records actual producers and inspects the resulting Mach-O and external relocation. The existing SDK fixture remains unchanged.

**Tech Stack:** CMake, Ninja, Ruby, Clang, llvm-nm, llvm-readobj and the existing Mach-O parser.

1. Copy the previously guest-tested caller without changing bytes; compile it and the existing relocation source using the original control flags. Check object Mach-O attributes and relocation without requiring a link plan.
2. Test valid and malformed link plans with real files and producer hashes; reject missing, changed or unlisted inputs and SDK startup/import archives before invoking the linker. Expose no native link target without an explicit plan.
3. Link only the plan's startup and ordered archives, with the canonical linker flags. Record compiler/linker identities, actual arguments, source/input hashes and output hash; invalidate stale results on failure.
4. Check native executables for code-defined RLD APIs and no fixed-VM load commands, and inspect module legacy attributes and helper relocation. Exercise negative tests and verify Ninja rebuilds after relevant changes. Guest execution remains a separate acceptance gate.

## Standalone use and current evidence

Configure with `cmake -G Ninja -S llvm/utils/nextstep/windowserver/rld-native-runtime -B <build>`; the dedicated build must be below `/mnt/build/llvm`. `NEXT_TOOLCHAIN` and `NEXT_SYSROOT` select canonical existing directories, and `NEXT_CLANG` optionally selects a separate compiler. The default `nextstep-native-rld-objects` target builds `rld-native.o` and `rld-module-reloc.o`; no executable target is exposed without a plan. The module is read directly from the existing `../rld-runtime/rld-module-reloc.c`.

Set `NEXT_NATIVE_RLD_LINK_PLAN` to expose `nextstep-native-rld-runtime`. The JSON has format `next-original-rld-native-runtime-v1`, a canonical absolute `startup` file, ordered `archives`, `inputs` mapping every startup/archive path to SHA256, `receipts` mapping receipt paths to SHA256, and `linker_sha256`. Optional `scope`, `experimental_standard_jump_sources`, and `no_aliases: true` describe bounded diagnostics; unrecognized fields and alias permission are rejected. The result sidecar captures the link plan, compiler and linker identities, actual arguments, object dependencies, inspection tools and output hash. The plan freezes specified input bytes; it does not replace the maintained source-producing targets or constitute a portable SDK.

`nextstep-test-native-rld-plan`, `nextstep-test-native-rld-config`, and `nextstep-test-native-rld-link-guard` exercise changed input/receipt/tool hashes, missing or duplicate membership, SDK and copied SDK rejection, stale result invalidation, output symlinks, and forged compiler arguments. The raw module is inspected for legacy text flags, alignment, an undefined external helper and its actual relocation. A native executable must define the RLD entry points and helper as code and contain no fixed-VM commands.

The original caller is byte-identical to the separately guest-tested SDK control source (SHA256 `99106c35fa24ebe7958cc9ac291f9c66158cae193d346a09515b131e00f2164b`). Standalone objects match that control's caller and module bytes. The SDK control's two guest cycles are evidence for the caller/module scenario only, not for the source-built runtime. With the supplied diagnostic source-only plan, the actual native link reached ld64 and failed on `_fsync` and `_ftruncate` referenced by streams `memory_funcs.o`; no executable or result receipt was retained. The original standard-jump inputs in that plan are experimental, not maintained runtime qualification. Native link and guest load/lookup/call/unload acceptance remain open.
