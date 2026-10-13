# Cross-audit: maintained NeXT consumer-input transformations

Audit snapshot: canonical metachicken at ea6088d3aa10d5a283aadf3ead3406c569a152d9, clean at inspection start (2026-10-13). During review the shared tree advanced to d5f094472f1d; that commit only adds SourceIntegrityAudit.md, revises WorkPlan.md, and adds subtree instructions. This report inventories the pre-correction implementation and is not a rollback receipt. I did not edit source trees, build, or run guest code.

The user’s current rule is stricter than “do not edit the archive”: generated copies and translated assembly are still consumer-source rewrites. Hash guards, unique-match checks, stage receipts, and read-only originals establish provenance, not original-source acceptance.

## WindowServer / DPS

windowserver/adapters/source-patches.json has 21 original paths and 71 replacements. stage_sources.rb applies it before C compilation. The first catalog entry was introduced by d2f82a85b54a; subsequent catalog changes are in ce69ce6840e5, 1b9abf0c8996, 432d37c06967, ea2af25771d0, 47f5a06baf82, and 1cceb41eadef.

| Original relative path | Adapter ID | Count | Effect |
|---|---|---:|---|
| stream/unixfopen.c | stream-unixfopen-cast-lvalue-store | 2 | Replaces cast-lvalue stores with explicit StmRec.data writes and narrows file size to int. |
| devpattern/patternpriv.h | devpattern-patternpriv-private-declaration | 1 | Deletes an extern declaration. |
| product/event.c | product-event-private-forward-declaration | 1 | Changes EventFlush linkage to static. |
| product/ipcstream.c | product-ipcstream-target-width-cast-lvalues | 2 | Rewrites data-pointer assignments as direct 32-bit storage-field writes. |
| product/ipcstream.h | product-ipcstream-readonly-procedure-record | 1 | Adds readonly to an extern object declaration. |
| product/machportdevice.c | product-machportdevice-port-assignment-expression | 1 | Splits a chained assignment into two assignments. |
| product/pscontext.c | product-pscontext-ipc-and-stream-contracts | 3 | Changes fork stream creation, failure returns, and Unix stdout ownership by flushing, duping, and fdopening a child descriptor. Runtime behavior change. Introduced 47f5a06baf82, extended by #152 commit 1cceb41eadef. |
| postscript/contextimpl.c | postscript-contextimpl-unix-fork-stream-rollback | 2 | Adds failure cleanup/invalidation for registered Unix child StmBody references before stream disposal. Runtime/GC behavior change from #152 (1cceb41eadef). |
| product/windowops.c | product-windowops-private-forward-declarations | 2 | Deletes private forward declarations. |
| bintree/causeset.c | bintree-causeset-private-forward-declaration | 1 | Deletes a forward declaration. |
| bintree/extent.c | bintree-extent-private-forward-declarations | 5 | Deletes forward declarations. |
| bintree/drivers.c | bintree-drivers-readonly-operator-vector | 1 | Adds readonly to the operator-vector parameter. |
| bintree/windowlist.c | bintree-windowlist-public-procedure-definitions | 2 | Changes two definitions from private to public. |
| bintree/layer.c | bintree-layer-static-prototypes | 18 | Adds static linkage to declarations. |
| fonts/fontbuild.c | fonts-fontbuild-explicit-pointer-storage | 21 | Replaces implicit pointer/local-state overlays with explicit fontCtx->fontBuild fields/casts. |
| graphics/gstates.c | graphics-gstates-explicit-extension-store | 1 | Replaces extension-pointer cast-lvalue assignment with explicit store. |
| graphics/pathpriv.c | graphics-pathpriv-fixed-coordinate-debug-trace | 1 | Converts fixed coordinates via fixtopflt before trace output; observable debug behavior change. |
| graphics/pathreduce.c | graphics-pathreduce-export-ordered-trapezoid-helper | 1 | Changes a helper from private to public for link closure. |
| graphics/stroke.c | graphics-stroke-remove-redundant-block-prototype | 1 | Deletes a block-scope declaration. |
| mp/mpconv12.c | mp-mpconv12-clang-safe-rotate-fallback | 2 | Disables GCC inline branch under Clang and supplies a C fallback masking count to 0..31; changes formerly undefined shift-by-32 case. |
| bitmap/bm34comp.c | bitmap-bm34comp-clang-safe-word-store-fallback | 2 | Disables GCC inline branch under Clang and adds a 32-bit store plus two-pixel pointer advance. |

Assembly: scripts/translate_asm.rb and stage_sources.rb translate all nine manifest-pinned .s inputs to generated .S files. Translator introduced 6a3a70a85d14; stage wiring 830da92f222e. It normalizes Motorola syntax/macros/directives. Two trap files opt in to dropping exactly two STABS records apiece. This changes source text and assembler input; omitted STABS also changes debug info.

prepare_compat_startup.rb preprocesses/translates a generated copy of original crt0.s, applies external-name mappings from IND_LIST, inserts _compat_init, and writes altered startup input. Startup integration and private state module adapters/legacy_mach_port_state.c were introduced in b293cda92e96; 25ceffe37e2a later matched IND_LIST ABI. legacy_mach_port_state.c defines executable-private PORT_ENABLED: a runtime shim. #140 guest/link acceptance depends on this generated startup and added object.

Shadow include inputs: CMake creates archival-include/mach.h from adapters/mach.h, and copies mach_extra.h, cthreads.h, compiler rld.h, and SDK mach-o/loader.h under legacy names (sys/loader.h). This overlay precedes source/SDK includes. Other include roots are DPS, mk-108.1, and SDK Mach headers.

Optional diagnostics are OFF by default but rewrite staged C when enabled: startup-diagnostics.json (867a73e4f51a), event-abi-diagnostics.json (00277de4b893), and screen-negotiation-diagnostics.json (060b06a0b260). They add writes/probes/early exits; their guest evidence is from instrumented images.

WindowServer uses -mcpu=M68020 -m68881 -g -O0 (DEVELOP) or -O1 (EXPORT), -std=gnu89, -fcommon, and selected warning demotions. Compile definitions reproduce STAGE, ISP, OS, PACKAGE_SPECS, and inject NEXT_WS_PROVENANCE. No -fpack-struct, -malign-int, or forced -include was found in this project.

## Other maintained original-source projects

The rewrite mechanism spans original/ and firmware/, not only WindowServer. These helpers and their first tracked introduction commits were checked:

| Helper | Introduction | Observed rewrite |
|---|---|---|
| original/prepare-libc-ansi.rb | 00ee8c9111fd | Removes old includes and stages selected header/source replacements. |
| original/prepare-libc-static.rb | 91c29e6f631a; expanded 4fba9843944c | Changes declarations/linkage, errno/exit types, inline FPU/frame-pointer assembly; generates adapted libc.h and a shim. |
| original/prepare-libc-stdio.rb | ab09470b2e94 | Changes exit declaration agreement and cast-lvalue pointer advances in exit.c, fread.c, fwrite.c. |
| original/prepare-libc-gen.rb | 6a999fb7b112 | Copies SDK aliases; changes declarations; changes random.c undersized-state return to saved old-state pointer and adds missing diagnostic argument; translates inline asm. 71 C units build. |
| original/prepare-libc-generated.rb | faac66da3288 | Stages RPCGEN/MIG output and changes host-tool interfaces, message layouts, and target declarations. |
| original/prepare-libc-threads.rb | d67ce6607a9e | Changes source prototypes/return handling, embedded AWK continue tokens and staged assembly. |
| original/prepare-libc-des.rb | archive work 00ee8c9111fd; dedicated DES adapter later | Changes DES round outputs from values to pointers and corrects expansion-table index; behavior change. |
| original/prepare-libdb.rb | 13d2692c8903 | Rewrites internal.h cast-lvalue length macros to ordinary lvalues; also force-includes errno.h. |
| original/prepare-libm-sdk.rb | ae39b2d67f8d | Stages SDK math-header copies removing __const__ on 36 declarations and 17 inline definitions. |
| original/prepare-objc.rb | f84c56ba6955 | Rewrites ObjC runtime selector/class-reference/data machinery and emits compatibility layout. |
| original/prepare-awk.rb | 9757d592f37b | Rewrites generated parser/lexer interfaces and original AWK C/header inputs. |
| firmware/lib/prepare-standalone-c.rb | 33ba766c40d2 | Changes prototypes and inline asm in stand/en.c, stand/sys.c, stand/diagnostics.c. |
| firmware/lib/prepare-rom-c.rb | df4c3a7cffab | Changes cast-lvalues/status-register asm, retains interrupt callees, inserts extracted interrupt entry code, changes RTC register selection, qualifies MMIO/DMA pointers. Later commits 3ae299b044a7, b54ffe8a4d58, f5803bcd0f38. Several edits change device accesses/behavior. |
| firmware/lib/prepare-standalone-asm.rb; prepare-rom-asm.rb; prepare-rom-asm-units.rb | 1cf724204d6e; 1cdbbf24218c/a4e80ad380ba | Preprocesses/translates Motorola syntax into LLVM MC input. |
| original/prepare-libc-csu-asm.rb, prepare-libc-mach-traps.rb, prepare-libc-next-sys-asm.rb | distinct original-libc commits | Translates startup/Mach syscall assemblies; indr -n rewrites external names in object outputs. |

Original/README.md documents the libc/gen, libdb, DES, and stdio edits; firmware/README.md documents standalone C, RELEASE040, and RTC/SCSI edits. Per-file source hashes do not make staged bytes unchanged.

## Flags and include substitutions

Cross-subtree CMake scan:
- No -fpack-struct or #pragma pack workaround was found.
- Original common compile policy uses -mcpu=M68040 -std=gnu89 -fcommon -fwritable-strings -fno-builtin -fno-stack-protector -fno-pic -fno-unwind-tables -fno-asynchronous-unwind-tables -O{level} plus -msoft-float. Firmware uses -ffreestanding, -fcommon, -fwritable-strings, -fno-builtin, -fno-stack-protector, -fno-pic, -msoft-float. next_dc also gets -fno-strict-aliasing.
- Forced includes outside WindowServer: original/LibraryTargets.cmake forces errno.h for libdb; original/LibcTargets.cmake forces generated mach_subtype_compat.h for libc Mach.
- Recipe definitions include CRT0, ASSEMBLER, PROF, STANDALONE, MONITOR, NeXT_MOD, __STRICT_BSD__, IEEE, INLINE_MATH, RESDEBUG. No compile-time symbol-rename flag found; the maintained indr -n helper does post-assembly external-symbol renaming.
- Generated include trees shadow names: libc-gen’s 21 SDK aliases; archival-include/sys/loader.h; WindowServer aliases above; RLD/sound profiling compat-include; generated MIG headers in generated/target-include preceding original/SDK includes. These alter declaration resolution.

## Git identification exception and issue validity

The narrowly approved source-version edit is firmware/lib/firmware.rb: generated copies of archived stand/bootvers.c and stand/diagvers.c append the full overlay hash while retaining historical SGS_VERS and VERS_NUM "108". Introduction 4722154667ea (same patch also appears as 22454bd97dc1); 9a72cd6e5c2d refreshes identity when the overlay changes. This is the only edit to retain under the stated exception.

Separate shell metadata is not automatically within that exception: original/prepare-shell.rb generates NEXT_SHELL_OVERLAY_GIT_HASH beside the shell build number. Keep/omit it only after confirming it is the same approved build-identification request; provenance hashes are not blanket permission to change version source.

- #152 CLOSED — acceptance invalid under the new rule. The stream ownership defect is independently evidenced by original source, but the repair and MAC72 acceptance depend on staged rewrites to product/pscontext.c and postscript/contextimpl.c. Reopen/retain defect as unresolved until handled without consumer-source patching.
- #140 CLOSED — acceptance depends on inserted startup hook/private state. Original mach/compat.c is unchanged, but generated crt0.s gets _compat_init and legacy_mach_port_state.c adds state. Fixture qualifies shim.
- #98 OPEN — compile/link/PS.VM receipts use base C patches, translated assembly, startup rewrite, and added Mach compatibility object. Historical observations do not establish original-source acceptance.
- #147 OPEN — SDK-only ABI assertions are clean tests; guest screen/event observations use optional source instrumentation and deliberate exit 149. Keep as diagnostic boundary, not product acceptance.
- #113 CLOSED — compiler issue remains supported by independent M68k backend tests and guest fixture. ROM-size delta/ROM boot result comes from firmware-generated source and assembly adapters; label as adapted-source integration, not unchanged original ROM build.
- #114 CLOSED — minimized backend regression and consumer source was not patched in LLVM; ChickenDOS validation exercises generated code for the same source. Preserve compiler fix.
- #109 and #110 CLOSED — scalar_storage_order CodeGen/DWARF compiler fixes are independent; later consumer-side changes were regression tests only. Preserve compiler fixes.

Root separately checked top-level build-original.rb, build-sdk.rb, build-static.rb: they orchestrate direct compilation/generation and are not source rewrite helpers. That does not make their subproject prepare-* targets clean.

