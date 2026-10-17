# Original Mach kernel bringup plan (2026-10-17)

Continue the approved external CMake/Ninja, unchanged-source approach in #97.
The first stage inventories mk-108.1 and attempts configuration-tool and target
object compilation. It does not substitute for generated RELEASE configuration,
a complete kernel link or boot acceptance. Existing original-source boot results
execute retained mk-108.28, a different source version.

- [x] Add a small external project at `llvm/utils/nextstep/kernel/` with explicit
  source/SDK/toolchain parameters, dedicated output below `/mnt/build/llvm/`,
  and no writes into the archive or shared compiler.
- [x] Inventory `conf/MASTER{,.next}`, `conf/DEBUG`, `conf/files{,.NeXT}`, original
  Makefiles and their generated-input recipes. Record missing paths separately
  from optional entries; an unfiltered file list is not a selected link manifest.
  Hash original source/header/assembly/grammar inputs before and after probes.
- [x] Reproduce parser generation from original config.y/config.l via maintained
  Ninja targets. Attempt the original configuration-tool C objects on the native
  host, with diagnostics visible. Do not inject replacement headers, change old
  sprintf semantics or execute an ABI-unsafe host tool.
- [x] Compile original `next/checksum_16.c`, a standard kernel source independent
  of generated device headers, using shared Clang at M68040/O0 and original
  kernel includes. Validate the Mach-O object architecture. This is a bounded
  compiler smoke check, not configuration or runtime acceptance.
- [x] Record configuration/MIG/assembly-offset generator requirements. Original
  genassym computes target ABI offsets and must not be executed as an x86 host
  program. Do not invent generated headers or copy incompatible SDK interfaces.
- [x] Run source identity and actual Ninja targets; record failures without
  claiming completion. Deduplicate/report new blockers on #97 or a focused issue.
  Commit and push each batch; integrate qualified work by rebase only.

Next stages depend on these findings: obtain faithful configuration outputs,
select RELEASE devices/options, qualify exact MIG outputs, reproduce target-ABI
assym generation, compile all selected sources, link native MH_PRELOAD at the
original address and perform fresh stock/source-ROM boot controls. Genuine
source defects and missing SDK/runtime inputs remain explicit. Broader flags
or source edits require their own justified scope; none is authorized here.

First-stage result: 809 original inputs verified and original checksum C input
compiled to MC68040 Mach-O. Configuration remains blocked by old yacc action
syntax rejected by Bison and host sprintf API incompatibility. Other host
objects were not compiled because parser generation failed. See
`llvm/utils/nextstep/kernel/README.md` for reproducible targets and evidence.
These completed probe tasks do not mark kernel configuration/link/boot done.

Configuration follow-up: LLVM now builds the original M68k config executable
and it emits 73 RELEASE files in the guest with untouched doconf. The faithful
route uses original installed yacc/lex output and the SDK's existing BSD mode.
See `NeXTSTEPMachConfigurationAcceptance.md`. Selected kernel object compilation,
MIG, target offsets, FPSP, kernel link and boot remain separate next stages.

MIG follow-up: `NeXTSTEPMachMigAcceptance.md` qualifies the source-built original
NeXT MIG for the mach/kern_server/kern_server_reply closures. Both formerly
missing-include consumers now compile unchanged; selected C coverage is 241/250,
assembly 1/3. Remaining original MIG recipes, #184–#187, target offsets, FPSP,
final link and fresh kernel boot remain open.

Target-offset follow-up: `NeXTSTEPMachAssymAcceptance.md` qualifies unchanged
M68040 genassym execution, repeated byte-identical assym.s outputs and 54 offset/
size comparisons against target record layouts. The original locore input
concatenation passes. Its preprocessing remains blocked by #185's escaped-hash
macros; locore assembly, FPSP, other MIG/link stages and kernel boot remain open.
