# VC++ 2.x x86 exception ABI plan

**Status:** Implemented and tested at O0/O1 under Wine with the supplied native MSVCRT20 runtime. Windows 95 guest and MFC acceptance remain separate under #228.

This plan covers C++ exception metadata for the 32-bit Windows MSVC target. It
does not promise general VC++ 2.2 language, library, or object-file
compatibility. The default modern MSVC ABI must remain byte-for-byte unchanged.

## Oracle findings

The original VC++ 2.2 compiler
(`/mnt/build/llvm/issue230-vc20-20261023/oracle/MSVC20/BIN/CL.EXE`) reports
version 9.10 and enables C++ exception handling with `/GX`. VC++ LINK 2.55 is
at the same private tool directory. Its C++ exception objects reference
`__CxxFrameHandler` and `_CxxThrowException@8`. The provided MSVCRT20 runtime
exports those entry points, but exports neither `__CxxFrameHandler3` nor the
`type_info` vftable.
The handler checks for FuncInfo magic `0x19930520`; current Clang emits
`0x19930522`. Passing Handler3 metadata to the old handler is rejected, so
changing only the handler symbol would be an ABI bug.

The VC++ 2.2 x86 FuncInfo header is eight 32-bit fields (32 bytes): magic,
maximum state, unwind-map pointer, try-block count, try-map pointer, IP-map
count, IP-map pointer, and ESTypeList pointer. It has no EHFlags field. The
unwind, try-block, and catch-handler map entries observed in scalar catch,
cleanup, nested catch/rethrow, and class-catch objects have the same field
shapes as current Clang's Handler3 maps. Their positions differ by four bytes
because Handler3 adds EHFlags after the eight-field header.

The registration node is three words at FS:0: previous node, handler, and try
level. Saved ESP is the adjacent word at node minus four. LLVM's current x86
lowering represents these as a saved-ESP field followed by the nested two-word
SEH node and try level; FS:0 points at that nested node. The layouts agree
relative to FS:0, so no separate registration-node layout is indicated by the
oracle.

Exception TypeDescriptors contain two pointers followed by the decorated
type name. VC++ 2.2 writes null to both pointers. Current Clang emits a
relocation to `??_7type_info@@6B@` in the first field, even under `-fno-rtti`;
that symbol is absent from MSVCRT20. For the tested class, old and current
Clang metadata use the same decorated type-name bytes. A typed class catch
succeeds with the old null-VFPtr descriptor.

The original compiler does not support standard C++ RTTI: `/GR` is ignored
and `dynamic_cast` is rejected. Exception TypeDescriptors are still required
for typed catches. This mode must not emit a `type_info` vftable relocation.

## Oracle receipts and limits

The license-free repro is
`/mnt/build/llvm/issue230-vc20-20261023/oracle/MSVC20/BIN/eh_runtime_test.cpp`.
It covers nested scalar catch/rethrow, an outer catch-all, stack-object
destruction, and typed class catch. The original compiler command was:

```sh
WINEPREFIX=/mnt/build/llvm/issue230-vc20-20261023/oracle/wineprefix \
WINEARCH=win32 WINEDEBUG=-all wine ./CL.EXE /nologo /c /GX /Od \
/Foeh_runtime_test.obj /Tp eh_runtime_test.cpp
```

VC++ LINK 2.55 linked the object without CRT startup code against the supplied
import library:

```sh
WINEPREFIX=/mnt/build/llvm/issue230-vc20-20261023/oracle/wineprefix \
WINEARCH=win32 WINEDEBUG=-all wine ./LINK.EXE /NOLOGO /NODEFAULTLIB \
/SUBSYSTEM:CONSOLE /ENTRY:entry /OUT:eh_runtime_test.exe \
eh_runtime_test.obj MSVCRT20.LIB
```

The resulting PE imports `_CxxThrowException` and `__CxxFrameHandler` from
`MSVCRT20.dll` and returned zero. Wine ran with
`WINEDLLOVERRIDES=msvcrt20=n`; the loader log
`/mnt/build/llvm/issue230-vc20-20261023/oracle/run/wine-native.log` records
the native module path beside the executable, rather than a Wine builtin.
The runtime came from
`/mnt/build/llvm/issue228-win95-20261023/private-sdk/MSVC20/REDIST/MSVCRT20.DLL`;
its resource reports FileVersion `2.11.000`, ProductVersion `2.10.000`, and
InternalName `MSVCRT20`. Its SHA-256 is
`a7d47ed69fc91d0a891eabfa39bec191ddf91a27e49404e10b044876a55de9c5`.
The supplied import library is
`/mnt/build/llvm/issue228-win95-20261023/private-sdk/MSVC20/LIB/MSVCRT20.LIB`
(SHA-256
`b562ad69d6d3aa1865f9ece38a2c3d293982a8790bfc5621e73c82fd7f2c4aba`). The
oracle PE SHA-256 is
`063be0d31944e2dfd0035259e68ad34a0621d5e4e4d064fdffb36b86173afb95`.

This proves a VC++ 2.2 compiler/runtime host baseline under Wine for the
listed constructs. It is not Clang mode validation, Windows 95 guest
acceptance, MFC qualification, or evidence for other MSVCRT20 builds. The
historical SDK, DLL, import library, objects, and executables remain outside
the repository.

## Proposed mode and plumbing

Use the explicit driver and cc1 option `-fmsvc2-eh`. Do not infer this ABI
from `-fms-compatibility-version`; language compatibility version remains an
independent control. Accept it only for C++ on a 32-bit x86 Windows MSVC
environment target (the i386-family triples), and diagnose non-MSVC, 64-bit,
non-Windows, and non-C++ targets. The option selects an ABI only; it must not
enable EH in a translation unit where C++ exceptions are disabled.

Plumb the option through `clang/include/clang/Options/Options.td`, the Clang
driver's cc1 argument construction and target validation, and a new
`LangOptions::MSVC2EH` field in `clang/include/clang/Basic/LangOptions.def`.
Parse and preserve the field through `CompilerInvocation`. In Clang CodeGen,
select a distinct personality named `__CxxFrameHandler` when this field is
set; retain `__CxxFrameHandler3` for the default path.

Add a distinct LLVM personality classification, provisionally
`EHPersonality::MSVC_CXX_V1`, in `llvm/include/llvm/IR/EHPersonalities.h` and
`llvm/lib/IR/EHPersonalities.cpp`. Recognize the exact `__CxxFrameHandler`
symbol as V1, while keeping `__CxxFrameHandler3` classified as the existing
modern `MSVC_CXX`; do not alias V1 to the Handler3 personality. Treat both as
scoped and funclet-based by including both in the existing
`isScopedEHPersonality` and `isFuncletEHPersonality` predicates. Update the
x86 WinEH lowering checks that currently special-case
`EHPersonality::MSVC_CXX` in
`llvm/lib/Target/X86/X86WinEHState.cpp` to accept both classifications and
reuse the existing C++ registration-node layout and funclet behavior. Make the
personality thunk call the function's selected personality symbol.

In `llvm/lib/CodeGen/AsmPrinter/WinException.cpp`, emit a Handler1 FuncInfo
for the new classification: magic `0x19930520`, the eight-field header, and
the existing map encodings, with no EHFlags slot. In
`clang/lib/CodeGen/MicrosoftCXXABI.cpp`, emit null VFPtr and spare fields for
exception TypeDescriptors under this mode. These changes are mode-gated; the
current Handler3 and TypeDescriptor outputs remain the default.

For RTTI semantics, make `-fmsvc2-eh` imply no standard RTTI and reject an
explicit conflicting `-frtti`. Use Clang's existing `-fno-rtti` diagnostics
for operations requiring runtime RTTI, such as polymorphic `typeid` and
`dynamic_cast`. EH TypeDescriptors still emit for typed catches, but both
leading pointer fields stay null. This behavior is part of the approved design.

## Required tests after approval

Add Clang Driver, CodeGen, and X86 backend tests for target/option diagnostics,
the old personality, magic, eight-field header, shifted table offsets, null
TypeDescriptor pointers, and absence of Handler3 or `type_info` vftable
references. Positive cases must cover scalar and class catches, nested
rethrow, and destructor cleanup. Negative tests must cover non-i386-family,
non-MSVC/non-Windows targets, non-C++ input, conflicting `-frtti`, and
standard RTTI operations. The same source without `-fmsvc2-eh` must continue
to check Handler3, magic `0x19930522`, EHFlags, and the vftable relocation.

Suggested test files are `clang/test/Driver/msvc2-eh.cpp`,
`clang/test/CodeGenCXX/msvc2-eh.cpp`, and
`llvm/test/CodeGen/X86/win-cxx-eh-v1.ll`.

Before claiming runtime compatibility, build a no-CRT-startup PE with the new
Clang mode, link it against the supplied `MSVCRT20.LIB`, and run it in the
isolated Wine prefix with `WINEDLLOVERRIDES=msvcrt20=n`. Require exit zero for
the same catch/rethrow/cleanup/class-catch scenario, verify imports name
`__CxxFrameHandler` and `_CxxThrowException` rather than Handler3, and retain
a loader log proving the native DLL path alongside a SHA-256 receipt for the
loaded file. Keep all historical Microsoft assets and binaries outside the
repository. This remains a host runtime test; Windows 95 guest acceptance is
separate.

## Supported consumer configuration

`-fmsvc2-eh` selects the measured VC++ 2.x exception ABI for 32-bit x86 Windows
MSVC C++ targets. It implies `-fno-rtti`, diagnoses `-frtti`, and leaves exception
enablement, the C++ language standard and `-fms-compatibility-version` independent.
Use `-fexceptions`/`-fcxx-exceptions` when exceptions are required. Standard RTTI
operations remain unavailable; typed exception catches still have descriptors.
Without this mode, modern Handler3 metadata and type-info vftable references
remain the default.

For the checked-in header-free acceptance fixture, with explicit entry and no
CRT startup, provide the original import library as an external input:

```sh
clang --target=i686-pc-windows-msvc -std=c++98 \
  -fms-compatibility-version=9.0 -fexceptions -fcxx-exceptions -fmsvc2-eh \
  -O1 -c "$LLVM_SOURCE_ROOT/clang/test/CodeGenCXX/Inputs/msvc2-eh-runtime.cpp" \
  -o runtime.obj
lld-link /nodefaultlib /machine:x86 /entry:entry /subsystem:console,4.0 \
  /osversion:4.0 /safeseh:no /dynamicbase:no /nxcompat:no \
  /out:runtime.exe runtime.obj "$MSVCRT20_LIB"
```

Supply the matching `MSVCRT20.DLL` at execution time. This fixture recipe does
not supply application startup, a C++ library or general historical SDK binary
compatibility. Compiler flags and library/startup selection for a full consumer
remain its separate integration work.

## Implementation and actual runtime results

Clang selects `__CxxFrameHandler`, emits null leading exception-TypeDescriptor
pointers and rejects unsupported target/language/RTTI combinations. LLVM treats
V1 as a distinct scoped/funclet personality and emits its eight-word FuncInfo
with magic `0x19930520`, without EHFlags. No Handler3 forwarding alias is used.

The stronger runtime fixture checks nested scalar catches and rethrow, inner
and outer destructor order during unwinding, a typed class payload, and exactly
one exception-object destruction after the catch. The authentic VC++ 9.10
oracle and Clang O0/O1 runs returned zero with native DLL loader receipts.
Both Clang optimization levels link directly with the original unmodified
MSVCRT20.LIB using LLD; no SDK-derived import bridge is needed for that path.

Qualification exposed two independent compiler/toolchain defects, fixed with
license-free regressions: #233 orders old long-format import headers/entries/
trailers correctly when archive member basenames collide, including auxiliary
symbol slots and cross-member symbol resolution; #234 models the EFLAGS clobber
at X86 CATCHRET so peephole optimization retains a required resumed comparison.
The latter reproduces with the modern Handler3 personality as well.

Modern default IR and O0 assembly for the same fixture match the preserved
baseline after normalizing only compiler version identity and holding the
compilation directory constant. Source/PE/object/DLL hashes, actual exit statuses,
commands and native loader logs are under
`/mnt/build/llvm/issue230-acceptance-20261024/`. The supplied DLL/import-library
pins are listed above. These are Wine host results, not Windows 95 guest,
interactive desktop or full MFC qualification.
