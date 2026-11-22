# Open Watcom parity roadmap

Updated 2026-09-23. This records the long-term direction and remaining work.
The experimental `-fwatcom-compat` profile now exists; its measured scope is
documented in `IA16WatcomCompatibility.md`. It is not full Watcom parity.

The bounded profile is parked after its 2026-09-23 closeout. Maintain its
regressions; resume expansion for a concrete consumer requirement or an
explicit priority change. The work packages below are the deferred roadmap,
not prerequisites for parking or claims of completed support.

## Objective and tracking

Make LLVM a practical replacement for Open Watcom DOS C/C++ development,
including an explicit compatibility profile for existing source. Keep code
generation and language semantics in maintained LLVM infrastructure, with
continuous upstream integration and regression coverage for fork extensions.

- DOS parity umbrella: [LLVM #46](https://github.com/ChickenParts/llvm/issues/46).
- Active 32-bit DOS/DPMI and DJGPP parity, including DOS-hosted Clang: [LLVM #45](https://github.com/ChickenParts/llvm/issues/45). See [DOS32Parity.md](DOS32Parity.md).
- Existing tiny/small runtime acceptance: `IA16DOSRuntime.md` (issue #37 closed).

Full Watcom parity includes its 32-bit extended-DOS configurations eventually;
the first phase focuses on 16-bit source, ABI and runtime coverage. DJGPP and
Watcom can share protected-mode infrastructure while retaining different
binary/executable compatibility profiles. Neither is satisfied by ordinary
LLVM i386 instruction selection alone.

## Work packages

1. Pin Watcom versions, options and a real application corpus. Build and run
   reference artifacts before attributing differences to LLVM.
2. Extend the existing opt-in `-fwatcom-compat` profile only against measured
   contracts. Keep ISO language standard selection distinct from compatibility
   defaults. Header selection, option mappings, broader dialect coverage and
   any standard-mode alias remain separate work; do not fake version macros.
3. Extend the bounded `#pragma aux` semantics and inline-assembly compatibility.
   Reuse and audit existing packing/segment handlers. Unsupported ABI-affecting
   constructs must produce diagnostics rather than silently disappear.
4. Certify the C ABI with mixed LLVM/Watcom calls in both directions. The
   measured small-model subset covers specific 16/32/64-bit integer signatures,
   register-pair allocation and whole-suffix stack fallback, a far-data pointer
   after one short, and explicit C calling-convention decoration. See the
   compatibility document for exact shapes and preservation limits. Arbitrary
   pointer placements, aggregates, floating-point values and variadics remain
   outside that evidence.
5. Extend the installed DOS runtime across medium, compact, large and huge
   profiles. The compiler already has five memory models and normalized huge
   pointers; the packaged runtime currently certifies tiny/small. Include
   cross-segment allocation and arrays, startup, libc/libm and DOS APIs.
6. Deliver hosted SDK selection through the driver, so ordinary consumers do
   not need private profile shell wrappers. Preserve host-header exclusion.
7. Establish DOS C++ runtime and source compatibility, then explicitly certify
   Watcom C++ binary compatibility: mangling, layout, vtables, member pointers,
   exceptions and RTTI. Existing IA16 C++ mangling tests use Itanium conventions.
8. Expand existing OMF/WLINK/JWlink/Microsoft interoperation to application-scale
   libraries, multi-segment images and usable debug information.
9. Validate debugger operations and ship a reproducible SDK with application
   tests and measured code-size/performance comparisons. Keep all fork-specific
   target/runtime/foreign-tool tests in regular upstream-integration CI.

The initial compatibility slice is integrated, with a checked-in differential
mixed-runtime fixture. Future expansion should follow concrete consumer needs
and genuine Watcom reference results, rather than treating the remaining
roadmap as prerequisites for using the existing bounded profile.

## Development tools and ownership proposal

Use a modern host for Clang/LLVM compilation. Run a small debugger/monitor on
DOS, with an optional modern host interface or remote build client. Full native
Clang/LLVM on an 8086 is a separate feasibility experiment, not a target-parity
gate. Existing Watcom remains a useful interim native-on-DOS development option.

[lDebug](https://pushbx.org/ecm/doc/ldebug.htm) is a concrete adoption candidate:
its core contributors offer MIT, 2-clause BSD or Fair licensing, while optional
extensions and compression components have their own conditions. Check the
chosen build's dependencies and actual symbol capabilities before adoption.
It is not yet established as an LLVM source-level debugger.

LLVM should own symbol/line emission, register and segmented-address semantics,
and host debugger integration. ChickenDOS could own packaging, process and
interrupt integration, and a target-side transport. No ChickenDOS delegation or
debugger selection has been made by this document. LLDB remote-protocol support
alone does not prove 16-bit source stepping or near/far stack unwinding.

Acceptance includes named breakpoints, source stepping, variable inspection,
near/far stack frames, segment changes, program termination and cleanup on an
8088-class target. OS loader defects such as ChickenDOS #12 remain independent
dependencies; validate compiler behavior on another supported DOS environment
when necessary and keep the OS failure visible.

## Translator alternative

A modern C/C++ to Watcom C/C++ translator would still require a capable host
for modern parsing, templates and lowering. Correct output must preserve object
lifetimes, exceptions, pointer representations and runtime behavior, while
retaining a dependency on Watcom. Treat a deliberately limited C-emission
experiment as separate research; it is not the proposed default architecture
for eliminating custom compiler requirements.
