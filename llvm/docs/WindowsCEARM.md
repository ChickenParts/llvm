# Windows CE ARM support

This tree has a bounded legacy ARMv4/ARMv4T COFF path for Windows CE 3.0
images.  The target triples are `armv4-unknown-windowsce` and
`armv4t-unknown-windowsce`.  CE code is emitted in A32 mode; for the
StrongARM path, use `-mcpu=strongarm1100 -marm`.

Legacy CE objects and images use `IMAGE_FILE_MACHINE_ARM` (`0x1c0`).  This is
distinct from desktop Windows ARM/ARMNT, which uses
`IMAGE_FILE_MACHINE_ARMNT` (`0x1c4`).  The distinction applies to object
recognition, relocations, import libraries, and the linker image header.

## Bounded toolchain validation

The following commands are the reproducible toolchain check.  They exercise
the compiler, object readers, import-library generation, and the CE linker
without requiring a Windows CE SDK or system libraries.  The build directory
is an example; use the candidate build selected for the acceptance run.

```sh
BUILD=/mnt/build/llvm/ce-arm-validation-20261011
SRC=/path/to/llvm

ninja -C "$BUILD" clang lld llvm-dlltool llvm-readobj llvm-objdump

"$BUILD/bin/clang" --target=armv4-unknown-windowsce \
  -mcpu=strongarm1100 -marm -ffreestanding -fdeclspec \
  -c main.c -o main.obj

"$BUILD/bin/llvm-dlltool" -m arm-wince \
  -d "$SRC/llvm/test/tools/llvm-dlltool/Inputs/wince/coredll.def" \
  -l coredll.lib
"$BUILD/bin/llvm-dlltool" -m arm-wince \
  -d "$SRC/llvm/test/tools/llvm-dlltool/Inputs/wince/winsock.def" \
  -l winsock.lib

# Omitting image-option flags exercises the CE defaults.
"$BUILD/bin/lld-link" /machine:arm /subsystem:windowsce,3.00 \
  /entry:main /nodefaultlib /out:ce-default.exe main.obj
"$BUILD/bin/llvm-readobj" --file-headers ce-default.exe
```

The default image has image base `0x10000`, subsystem version 3.00, no base
relocation directory, and no `DYNAMIC_BASE`, `NX_COMPAT`, or
`TERMINAL_SERVER_AWARE` characteristics.  These are the fixed-image defaults
used by the legacy CE loader.  `/base`, `/fixed[:no]`, `/dynamicbase[:no]`,
`/nxcompat`, and `/tsaware` remain explicit controls; the CE tests also link
with those options to verify that an explicit choice is preserved.

The focused lit coverage for this path is:

```text
clang/test/Driver/arm-windowsce.c
clang/test/CodeGen/windowsce-armv4.c
clang/test/CodeGen/windowsce-armv4-codeview.c
clang/test/CodeGen/windowsce-arm-abi.c
llvm/test/MC/ARM/windowsce-armv4-coff.s
llvm/test/Object/coff-arm-ce-magic.test
lld/test/COFF/arm-ce.test
lld/test/COFF/arm-ce-import.test
lld/test/COFF/arm-ce-branch-addend.test
llvm/test/tools/llvm-dlltool/machine-opt.def
llvm/test/tools/llvm-dlltool/wince-arm-imports.test
llvm/test/tools/llvm-readobj/COFF/arm-ce-legacy-unwind.yaml
```

The tests cover A32 calls and global-address relocations, ARM legacy COFF
magic, the CE machine and subsystem fields, the `BRANCH24`, `BLX24`, `ADDR32`,
`ADDR32NB`, `SECTION`, and `SECREL` relocations, and ordinal import thunk
linking.  The compiler test also checks that `wchar_t` is 16 bits for this
target.

## CE import definitions

The checked-in definitions in
`llvm/test/tools/llvm-dlltool/Inputs/wince/` are generated from pinned Rooster
extraction artifacts.  Their hashes and the Ruby `--check` regeneration
command are recorded in that directory's `README.md`; regeneration must use
those same inputs.

`coredll.def` contains 1,226 ordinal-only exports.  This matches the eVC
oracle's COREDLL import style, including entries such as `GetLastError @516`
and `Sleep @496`.  `winsock.def` contains 33 named exports, including
`WSACleanup`, `connect`, `recv`, `send`, `socket`, and `WSAStartup`.  The
definitions therefore preserve the observed split between COREDLL ordinal
imports and WINSOCK named imports.  `llvm-dlltool -m arm-wince` emits legacy
ARM import members with machine `0x1c0`, and `lld-link /machine:arm` consumes
them in the CE link tests.

## Desktop ARM compatibility

The desktop Windows ARM path remains ARMNT.  `arm-wince` is the explicit
`llvm-dlltool` spelling for the legacy machine, while the existing desktop
ARM/ARMNT selection and ARMNT relocation and unwind tests remain unchanged.
The CE subsystem selects the legacy image defaults when linking an ARM image;
it does not change the desktop ARMNT behavior.

## Current limits

This support is still bounded by the following acceptance limits:

* Guest execution on a Windows CE image is pending. The reference guest is
  still at its welcome wizard; no candidate execution is claimed.
* The eVC3 ABI probes cover packed 64-bit argument registers, indirect small
  structure results, large structure arguments, eight-byte 64-bit member
  alignment, enum and long-double size, wide strings, and builtin varargs.
  These measured cases have regression coverage; full C/C++ runtime and ABI
  conformance is not claimed.
* Use Clang resource headers for compiler facilities such as `stdarg.h`. The
  eVC ARM header implements `va_start` using compiler-specific stack arithmetic;
  it does not cause Clang to save variadic argument registers.
* Legacy CE `.pdata` is not an ARMNT WinEH format.  `llvm-readobj --unwind`
  avoids the ARMNT decoder and reports a controlled unsupported legacy format
  when such a section is present; no legacy unwind decoder is claimed.
* Clang object generation is covered.  This document makes no claim about an
  integrated Clang driver link path or automatic CE SDK/system-library
  selection.
* ARM4/ARM4T CodeView coverage checks the emitted CodeView machine tags
  (`ARM4`/`0x61` and `ARM4T`/`0x62`).  Broader debugger and debug-ABI
  compatibility remains outside this acceptance scope.
