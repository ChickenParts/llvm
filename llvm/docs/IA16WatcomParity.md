# Open Watcom parity roadmap

Updated 2026-09-15. This records the requested direction and proposed work
packages; it does not claim the compatibility mode or debugger integration
already exists.

## Objective and tracking

Make LLVM a practical replacement for Open Watcom DOS C/C++ development,
including an explicit compatibility profile for existing source. Keep code
generation and language semantics in maintained LLVM infrastructure, with
continuous upstream integration and regression coverage for fork extensions.

- Active DOS umbrella: [LLVM #46](https://github.com/ChickenParts/llvm/issues/46).
- Deferred 32-bit DOS/DPMI and DJGPP parity: [LLVM #45](https://github.com/ChickenParts/llvm/issues/45).
- Existing tiny/small runtime acceptance: `IA16DOSRuntime.md` (issue #37 closed).

Full Watcom parity includes its 32-bit extended-DOS configurations eventually;
the first phase focuses on 16-bit source, ABI and runtime coverage. DJGPP and
Watcom can share protected-mode infrastructure while retaining different
binary/executable compatibility profiles. Neither is satisfied by ordinary
LLVM i386 instruction selection alone.

## Work packages

1. Pin Watcom versions, options and a real application corpus. Build and run
   reference artifacts before attributing differences to LLVM.
2. Design an opt-in Watcom dialect/driver profile. Keep ISO language standard
   selection distinct from compatibility defaults. Exact option spelling and
   any standard-mode alias are proposals until reviewed. Specify macros,
   version claims, header selection, option precedence and diagnostics.
3. Implement `#pragma aux` semantics and required inline-assembly compatibility.
   Reuse and audit existing packing/segment handlers. Unsupported ABI-affecting
   constructs must produce diagnostics rather than silently disappear.
4. Certify the C ABI with mixed LLVM/Watcom calls in both directions. The
   measured small-model subset now covers nonvariadic 32-bit integer
   `__watcall` arguments, including register-pair allocation and whole-suffix
   stack fallback. Far pointers, 64-bit arguments, aggregates, floating-point
   values and variadics remain outside that evidence.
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

First implementation slice: differential C ABI and Watcom-header fixtures,
followed by the compatibility profile and the `aux` subset required by a real
consumer. This is a design proposal, not authorization to fake Watcom version
macros or claim compatibility from syntax acceptance alone.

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
