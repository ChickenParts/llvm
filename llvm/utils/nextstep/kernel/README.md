# Original NeXTMach kernel probes

The qualified 2026-10-17 follow-up builds and executes the original M68k `config`
tool and produces 73 RELEASE configuration files. See
[`NeXTSTEPMachConfigurationAcceptance.md`](../../../docs/NeXTSTEPMachConfigurationAcceptance.md)
for commands, receipts, guest execution and remaining gates. The initial probes
below preserve the diagnostic route; their failures do not block the qualified
original-tool route.

Use `NEXT_CONFIG_GENERATED_DIR` to supply the SHA256-receipted, unchanged outputs
of installed original yacc/lex. `generated-config.rb` checks the original grammar
and all output bytes before the Ninja copy step. `kernel-config-target-objects`
compiles the six original units plus parser/scanner for M68k in the SDK's existing
BSD environment. With `NEXT_CONFIG_LEX_ARCHIVE` pointing to original M68k libl.a,
`kernel-config-target` links the guest executable. No host config program is
executed. Generated inputs, SDK and retained library remain external.

`NEXT_YACC` selects an explicit modern generator for diagnostic experiments
(byacc is preferred when available, otherwise Bison). Modern byacc accepts the
old grammar, but its generated ANSI parser and the Flex scanner are not qualified
for the historical BSD environment. Do not patch those generated files or
invent shadow headers to force them. Original guest outputs are the tested route.

This external CMake/Ninja project begins #97 kernel bringup. It reads the
archived mk-108.1 sources directly and writes only into a dedicated build below
`/mnt/build/llvm/`. Original Makefiles and source bytes remain untouched.
The maintained RELEASE image stages now connect the verified object closure to
version and swap generation and a strict final-link attempt; a validated image
has not yet been produced.

```
cmake -G Ninja -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/next-kernel-20261017 \
  -DNEXT_MACH_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTMach/mk-108.1 \
  -DNEXT_SYSROOT=/mnt/build/llvm/nextstep-bringup/sdk-nextstep31 \
  -DNEXT_TOOLCHAIN_ROOT=/mnt/build/llvm/metachicken-llvm
ninja -C /mnt/build/llvm/next-kernel-20261017 kernel-source-identity kernel-checksum-object
```

`source-inventory.json` pins source/header/assembly/grammar inputs, Makefiles,
configuration lists and version inputs. Reconfiguration verifies rather than
replaces the initial receipt. The unselected `conf/files{,.NeXT}` entries include
optional components and generated objects: they are not a selected link manifest.
The default Ninja target checks input identities only. The checksum probe emits
an M68040 Mach-O relocatable object at O0; successful compilation is not runtime
or kernel configuration acceptance.

Explicit generator probes:

```
ninja -C /mnt/build/llvm/next-kernel-20261017 kernel-config-parser
ninja -C /mnt/build/llvm/next-kernel-20261017 -k 0 kernel-config-host-objects
```

The original grammar currently fails modern Bison on old `= { ... }` actions.
Flex produces its scanner, but parser generation is incomplete. The independent
`mkswapconf.c` host object fails on historical `char *sprintf()` versus native
libc's `int sprintf(...)`. No host executable is linked or run. Other config
objects remain blocked by the parser header, so they are not claimed compiled.
Do not remove action syntax or substitute function declarations to force them.
The parser products are permitted generated outputs from the untouched grammar;
they are never patched after generation.

The original kernel build also requires:

- `doconf` and `config` outputs: RELEASE device/option selection, count/feature
  headers, ioconf and swap configuration. The archive has MASTER inputs and a
  generated DEBUG configuration, but no working `conf/config` binary or generated
  RELEASE build tree. DEBUG does not establish RELEASE configuration.
- Original MIG recipes in `kern`, `kernserv`, and `nextdev`. A matching generator
  and output provenance must be qualified; no newer SDK interface substitution.
- `next/genassym.c`: offsets for the **target** ABI. Its original recipe executes
  a compiled generator, so running it as a native x86 program would be wrong.
  Qualify target execution or an independently validated target-layout approach.
- Original `fpsp/conv.c`, `.sa` sources and Makefile conversion/assembly/link
  recipe. `fpsp/fpsp.o` is a generated standard entry, not a missing source.
- Original version generation and final MH_PRELOAD link at `0x04000000`.

The unselected lists also reference absent `nextdev/ldd.c` (optional `ldd`),
`des/des_crypt.c`, `des/des_soft.c`, and `rpc/auth_des.c` (optional `secure_nfs`).
Their absence must not be called a RELEASE blocker until actual selection is
known. Original NeXT `.sa` conversion via its own generator is distinct from
rewriting original assembly to work around an unsupported instruction.

2026-10-17 evidence: `/mnt/build/llvm/next-kernel-20261017/`. Identity checks pass
for 809 inputs, and `llvm-readobj --file-headers objects/checksum_16.o` reports
Mach-O/MC68040/Relocatable. `probe.log` and `host-probe.log` preserve the failed
configuration attempts; `qualified-probes.log` records the passing bounded pair.
The booted original disk has directory entries for `/usr/bin/{yacc,lex,mig}`;
`/usr/etc/config`, `/bin/cc`, `/usr/bin/cc`, `/bin/as`, `/bin/ld` were not found
at the tested paths. These observations do not yet qualify tool versions or
executable dependencies. The guest was paused again after the read-only inventory.

Next: provision a faithful historical parser/configuration toolchain, reproduce
RELEASE outputs without editing inputs, then add the selected object graph,
MIG and target-offset stages. The source-built ROM/standalone boot currently
uses retained mk-108.28; it does not validate a newly built mk-108.1 kernel.

## Selected RELEASE object graph

Set `NEXT_KERNEL_RELEASE_DIR` and `NEXT_KERNEL_RELEASE_RECEIPT` to the previously
verified RELEASE directory and receipt. `release-manifest.rb` verifies provenance
and reads literal source lists without executing the generated Makefile.
`kernel-release-c-objects`, `kernel-release-asm-objects`, and
`kernel-release-ioconf-object` attempt the actual selected inputs. Extra flags
are explicit `NEXT_KERNEL_C_FLAGS` / `NEXT_KERNEL_ASM_FLAGS` cache strings.
No SDK Mach interfaces substitute for missing original kernel inputs.

`NEXT_KERNEL_KMSG_RETURN_FIX=ON` enables the specific source correction Bryce
authorized for #212: add `return kmsg;` to `kern_msg_allocate`. The default is
OFF. A helper verifies the archived `ipc_basics.c` hash and creates a corrected
copy in the build directory; the archive stays unchanged. The final image
receipt records the corrected source and a receipt containing both hashes and
the authorization. This is a source-corrected kernel, rather than acceptance
of completely unmodified sources. No other source correction is implied.

`NEXT_KERNEL_LOOKUPD_PORT_FIX=ON` enables the #275 source-kernel compatibility
repair for NeXTSTEP 3.1 Mach trap 35. A hash-pinned helper creates a corrected
build-owned `syscall_sw.c` containing the retained 3.1 kernel's lookupd-port
registration/query behavior and one-argument trap-table entry. The archived
mk-108.1 source remains unchanged. `kernel-lookupd-port-fix-test` verifies the
transformer, exact bounded changes, input rejection, and receipt independently
of a complete kernel build. Images built with the option record the
`approved-lookupd-source` and `approved-lookupd-source-receipt` identities.
This option does not modify libsys, authentication data, or QEMU and does not
by itself close #272's later panic investigation. The option defaults to OFF.

`NEXT_KERNEL_PRIVEXEC_FIX=ON` opts into the #278 NeXTSTEP 3.1
`setprivexec` and task-security compatibility overlay. The generated files
preserve the original `struct proc` layout and archived inputs. The provider
returns the previous signed flag value (0 or -1), clears it in process 0 and
new or recycled children, and uses it together with effective UID in the
existing task and exception port security checks. Successful task-by-PID
lookup also performs the retained privilege check and sets the current root
process's flag when it has a process record. The profile also restores the
retained `suser` null-process guard, preserving error and accounting state.
The flag survives exec.
The build verifies original hashes, regenerated output and its receipt on each
image build; `kernel-privexec-fix-test` checks source and output tampering.
`kernel-privexec-suser-test` exercises privilege checks and the null-process
edge.
`kernel-privexec-lookup-test` exercises lookup success, authorization,
failed targets and privilege-check side effects.
`kernel-privexec-layout-test` checks the target structure size and offsets,
and `kernel-privexec-dependencies-test` checks compiler depfiles for the
selected header.
`privexec-transition.s` is a freestanding trap-4 fixture for the signed
return-value and nonzero-argument cases.
The profile is disabled by default. Guest qualification of all security and
process-lifecycle cases remains separate from the build target.

`NEXT_KERNEL_SPL_OPERAND_FIX=ON` applies the #272 word-width correction to
`SPLU_MACRO` through a hash-pinned, build-owned `next/spl.h`. Only the computed
SR input is cast to `short`, matching the existing `splx` input. A 32-bit
memory alternative otherwise lets `movw` read the zero high word and clear
supervisor mode on big-endian M68k. The option defaults to OFF. Kernel C
compilation searches this single-header overlay first; archived headers and
assembly preprocessing are unchanged. The final image records the generated
header and repair receipt. `kernel-spl-operand-fix-test` verifies the exact
change, source identity, and 16-bit target inline-assembly input.

For the qualified O0 RELEASE kernel, include `-fgnu-register-asm-outputs` in
`NEXT_KERNEL_C_FLAGS`. Original `next/spl.h` declares register-local `int`
outputs for word-sized SR saves; this existing default-off mode selects their
explicit register alternative, matching archived GNU output, and preserves the
low word used for SR restoration. Without it, a permitted memory alternative
writes only half of the 32-bit output slot. This does not define the untouched
upper bits, change ordinary locals, or relax memory-only constraints. Leave
configuration-generator flags independent. Do not rewrite the original headers.

The latest profile compiles 250/250 C and 3/3 assembly inputs, plus generated
`ioconf.o`, offset-driven `locore.o` and the FPSP aggregate. See
[`NeXTSTEPScopedImplicitFunctionAcceptance.md`](../../../docs/NeXTSTEPScopedImplicitFunctionAcceptance.md)
for #187's approved opt-in mode, fresh corrected-RELEASE generator receipts and
remaining final link/boot gates. A fresh original
config-generator run with explicit `NEXT_CONFIG_C_FLAGS=-fnext-argument-evaluation-order`
also produces a compilable, correctly populated `ioconf.c`. See
[`NeXTSTEPKernelLanguageModesAcceptance.md`](../../../docs/NeXTSTEPKernelLanguageModesAcceptance.md)
for the preceding approved default-off modes and shared compiler validation.
Earlier checkpoints are recorded in
[`NeXTSTEPMachReleaseCompileAcceptance.md`](../../../docs/NeXTSTEPMachReleaseCompileAcceptance.md)
and [`NeXTSTEPEscapedHashAcceptance.md`](../../../docs/NeXTSTEPEscapedHashAcceptance.md)
for their exact flags and failed rules. These targets intentionally expose
remaining failures. The full original RELEASE executable now passes static image
validation; guest boot acceptance remains separate (see #211).

When the verified RELEASE, MIG, assym and FPSP inputs are configured,
`kernel-release-image` runs the original `conf/newvers.sh` in the build-owned
`kernel/RELEASE` directory, compiles its generated `vers.c`, compiles the
unchanged `next/swapgeneric.c`, and copies `swapgeneric.o` byte-for-byte to
`mach.swap`. The generated version string keeps the original build identifier
and adds the first 12 hex digits of the maintained overlay revision; generation
fails if the resulting string and NUL exceed the original 128-byte array. The
full revision and source/input hashes go in the image receipt.

The final link uses the literal generated RELEASE `OBJS` order, with `locore.o`
before it, then `ioconf.o`, `vers.o` and `mach.swap`. It invokes static M68K
`MH_PRELOAD` linking at `0x04000000`; it adds no libraries and omits no selected
object. Unresolved symbols remain hard linker errors. The receipt is written
only after validation confirms the M68040 image, allowed load commands, adjacent
TEXT/DATA VM and file payloads, section containment, `_start` and the
`LC_UNIXTHREAD` PC, no undefined symbols, and the exact `mach.swap` copy. This
does not test guest boot. The link and validation run as one transaction: stale
image/receipt files are cleared before linking, and both outputs are removed if
linking or validation fails. Linker diagnostics are streamed unchanged.

Run `ninja -C <consumer-build> kernel-image-validation-test` to exercise the
maintained validator against a synthetic passing MH_PRELOAD and mutations for
entry-PC mismatch, a dynamic-link command, VM and file gaps, and a section file
range outside its segment. Run `ninja -C <consumer-build> kernel-release-image`
for the original-object link attempt and receipt. A failed final link leaves no
image validation receipt.

## Original MIG generation

`kernel-mig-preprocess` prepares the three original interface streams for the
current missing-include closures. With `NEXT_MIG_SOURCE_ROOT` and
`NEXT_MIG_LIBC_HEADERS` selecting the matching archived MIG/libc headers,
`kernel-migcom-target-objects` builds all 13 original generator C inputs;
`kernel-migcom-target` links the M68k guest tool when original libl.a is supplied.
The shipped parser/scanner are read unchanged and their inputs are inventoried.

Set `NEXT_KERNEL_MIG_DIR` to receipted, unmodified guest outputs to enable
`kernel-mig-identity` and the kernel consumers' generated include closure.
The MIG checkpoint built 241/250 selected C objects, including
mach_user_internal.o and kern_server_handler.o. See
[`NeXTSTEPMachMigAcceptance.md`](../../../docs/NeXTSTEPMachMigAcceptance.md)
for the original recipes, required historical predefines, failed generator
controls and remaining gates. The installed disk MIG is incompatible with this
archive; do not substitute SDK headers or rewrite its emitted C.

## Target assembly offsets

With `NEXT_KERNEL_LIBC_HEADERS` selecting original libc-34.1 headers,
`kernel-genassym-object` and `kernel-genassym-target` build the original M68040
offset generator. Execute it in the original guest, preserve both repeated
outputs and pin their receipt. `NEXT_KERNEL_ASSYM_DIR` enables
`kernel-assym-identity`, `kernel-locore-input`, `kernel-locore-preprocess` and
`kernel-locore-object`. Input preparation and preprocessing pass with the
approved `-fgnu-escaped-hash` mode; native MC68040 locore assembly now passes.
The result is an inspected Mach-O relocatable, also reproduced byte-identically
with the shared compiler. See
[`NeXTSTEPLocoreBitOpsAcceptance.md`](../../../docs/NeXTSTEPLocoreBitOpsAcceptance.md)
for #188 closure and remaining kernel link/runtime gates.
See [`NeXTSTEPMachAssymAcceptance.md`](../../../docs/NeXTSTEPMachAssymAcceptance.md)
for commands, dependency provenance, target-layout comparisons and limits.
No host execution, generated-offset editing or assembly translation is used.

## Original FPSP converter

With `NEXT_KERNEL_LIBC_HEADERS` selecting original libc-34.1 headers,
`kernel-fpsp-source-identity`, `fpsp-converter-object` and
`fpsp-converter-target` pin the original literal `SA` list and build the unchanged
M68040 converter against the retained NeXT runtime. The archived Makefile is read
as data, never executed. No host converter or replacement translator is used.

Guest execution qualifies 37 original streams twice, with matching output hashes
and all 111 conversion/comparison statuses zero. Set `NEXT_KERNEL_FPSP_DIR` to
the execution root containing `RESULT.json` and `guest-output/` to enable
`kernel-fpsp-identity`, `kernel-fpsp-inputs`, `kernel-fpsp-preprocess`,
`kernel-fpsp-objects` and `kernel-fpsp-relocatable`. They verify the current
converter, original inputs, both complete output sets and all statuses before
copying unchanged bytes. Every consumer build rechecks/restores copied inputs.

All 36 streams preprocess and **36/36 objects assemble** with zero operand
diagnostics/assertions. The original-order `fpsp.o` relocatable aggregate links
through the maintained target and is byte-identical with the shared compiler.
Locore remains byte-identical. #189 and #192 are fixed; #190's assembly/link
gate is complete. The final kernel link still exposes unresolved runtime/source
symbols; FPSP runtime and kernel boot remain #97.
See [`NeXTSTEPMachFpspAcceptance.md`](../../../docs/NeXTSTEPMachFpspAcceptance.md).
The latest checkpoint is
[`NeXTSTEPFPSPCompleteAssemblyAcceptance.md`](../../../docs/NeXTSTEPFPSPCompleteAssemblyAcceptance.md).

The optional `NEXT_CONFIG_C_FLAGS` string applies explicit compiler compatibility
options to the unchanged M68k config generator, including its original yacc/lex
outputs. It defaults to empty and does not alter host tools or frozen RELEASE
outputs. Regenerate and qualify configuration after changing this policy.
