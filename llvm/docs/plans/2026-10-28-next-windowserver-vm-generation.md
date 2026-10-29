# Original WindowServer PS.VM generation acceptance plan

**Goal:** Run the original DEVELOP PS.VM recipe using the qualified source-built
server, without editing archived sources or initialization scripts.

**Architecture:** An external Ninja experiment stages original PostScript inputs
byte-for-byte, reproduces the explicit Makefile generators, and runs the target
server only in a disposable headless guest. Exported guest artifacts establish
results; screenshots establish observation only.

**Tools:** Ruby, Ninja, the shared Clang preprocessor, original sed transformations,
pinned QEMU/source-kernel guest, and the existing read-only UFS result reader.

- [x] Pin product/Makefile, make-config, makefile.common, the executable, source
  scripts and preprocessor headers. Verify the actual original PACKAGES ordering
  and all active makevm.ps resource references before executing.
- [x] Stage original .ps files preserving relative directories. Generate
  registernames.ps from PACKAGES/wildcard membership and makevm.ps using the exact
  archived sed recipe. Generate exec_copyright.ps through the archived CPP/sed
  pipeline and record commands, diagnostics, dependency and output hashes.
- [x] Package the qualified executable and generated/unchanged resources. Execute
  the archived DEVELOP VMFLAGS, STREAMKEY, VERSION and makevm expression in a fresh
  child of the accepted source-kernel image. Do not substitute a host generator,
  SDK server, source patch, fabricated resource or preexisting PS.VM.
- [x] Export the result and exact staged inputs from the stopped guest read-only;
  verify payload bytes before classifying success or the first failure. Stop and
  verify cleanup of owned QEMU/NBD processes.
- [x] If generation fails, trace its first genuine error without editing original
  sources. Attribute setup, missing resources, source/runtime and compiler/emulator
  defects separately and update #98/#217 or a distinct issue only with evidence.
- [x] Use the qualified experiment to define a maintained default-off CMake/Ninja
  generation target and independent input/provenance guards. A PS.VM file alone
  does not qualify loading/restoring it, server startup or desktop behavior.

Baseline: metachicken e6a3ee0ee62c; shared Clang compiled at 2ba294c4cdbc,
SHA256 be08c7319605595bfbc970f0267bdae4ca3ac1c72c46b826ddb8d678ed4448b9.
The source-linked server has SHA256
a03de839a0b690f7874808b431266e180cd285aeec9e5e6c613b8c2b668501fe and passed
names-registration/arithmetic bootstrap with SERVER_RESULT=0. Full original VM
generation is not yet accepted. All experiment artifacts belong beneath
/mnt/build/llvm/next98-vm-generation-20261028/.

Host generation completed with 64 unchanged archived scripts and 71 pinned
inputs. registernames.ps and exec_copyright.ps match the archived generated
outputs byte-for-byte; makevm.ps is produced by the original sed substitutions.
Original preprocessor diagnostics (17 warnings) are retained, without warning
demotions. Evidence: INPUTS.json, HOST-GENERATION.json, prepare.rb, copyright.d,
and copyright.cpp.log in the experiment directory. Guest generation was still
pending at that host-preparation checkpoint.

## Verified generation and restore, 2026-10-28

The original DEVELOP recipe completed with `VM_GENERATOR_RESULT=0`. It produced
PS.VM at 154053 bytes, SHA256
`7386cef2ab54ab1d217f8136e4dd47a46c0e41c5cde79f6343f2e578d9964848`.
The same source-built server then restored that VM and evaluated the ordinary
PostScript expression `1 2 add == (VM98_RESTORE_PASS) print flush quit`, printing
3 and the marker and returning `VM_RESTORE_RESULT=0`.

The stopped guest was exported read-only. All 70 executable/script payload files
and 71 original recipe/source inputs match the host hashes. Result archive
SHA256: `5dccff4833e5dd4732839b069c8f7fd45642216c27a6134535a449ec71f982b7`.
`RESULT.json`, `verify-results.rb`, `HOST-GENERATION.json`, `INPUTS.json`,
`RESTORE-INPUTS.json`, and `results/verified/` contain the independently checked
status, actual commands, tool identities, staged bytes, generated VM and logs.
Both the original source and generated VM remain preserved in the artifact
folder. All owned headless QEMU and NBD processes were stopped and host-visible
cleanup was verified.

Restore also attempts optional installed display drivers. The installed
NeXTdimension.psdrvr/reloc has 73 imports, including all 20 symbols reported as
unresolved by original RLD. Its exact input was extracted and hashed; it is
50112 bytes with SHA256
`2e6b8fd5627597adfd03d8a78969698e380108070a434519e5773c3b42992f1f`.
Three genuine N_INDR provider definitions exist in the current runtime archive
but are absent from the final executable; 17 remaining reported names are not
provided by the current graph's archives. Audits and source candidates are
recorded in #266, keeping this optional-driver task separate from resident
MegaPixel/basic cube acceptance. No compiler bug, source repair, ignored
undefined, new alias or successful driver initialization is claimed here.

The next implementation is a maintained default-off CMake/Ninja VM-resource
bundle/generation workflow using this qualified recipe, followed by actual
server startup/rendering/input/client acceptance. This interpreter generation
and restore result does not establish the full WindowServer or desktop gates.

## Maintained workflow and normal startup attempt, 2026-10-28

`llvm/utils/nextstep/windowserver/native-vm/` implements the standalone,
default-off CMake/Ninja profile. Source/recipe pinning, actual Clang/sed resource
generation, a guest bundle, live checks, and independently exported guest-result
import are maintained targets. See its README for configuration and commands.
The old SDK-linked bundle target remains separate. Independent Terra6.1High
review found stale-evidence/input-preservation edges; all reported important
findings were fixed with failing-then-passing regressions. The final reviewer
found no further important issues. Four maintained host test groups passed,
including configuration/output aliases, source/producer/payload corruption,
result parser checks, explicit-input preservation, refused-generation freshness,
and failed-tar export handling. Synthetic parser fixtures carry no runtime claim.

A fresh source-kernel guest then ran the reviewed maintained bundle, with both
actual generation and arithmetic restore returning zero. Its raw result archive
SHA256 is `202439ef6b27e9718a25093779b8403aceb9ddf7c70b9e8a8e0c8c59e3ee6280`.
The maintained import target verified the live bundle, all tested payload bytes,
statuses and markers, and imported a 154053-byte VM with SHA256
`d49844785ca5ac5853e5eae9c261df35401cb4310252f2f6cc49097e9f76590f`.
Evidence: `/mnt/build/llvm/next98-native-profile-20261028/`, including
`BUNDLE-REVIEWED-TRANSFER.json`, `TRANSFER-REVIEWED.json`, host red/green logs,
`exported/extraction.json`, `build/acceptance.json`, `build/imported/`,
`import.log` and the pinned guest launch record. No original source was edited.

A separate probe invoked the same server with its normal default entry point.
It reported `Fatal system error at 0x20334`; the process probe returned 1.
Generic M68040 disassembly maps this address to the return immediately after
`_CantHappen` in `BPRevealBecause`, on the failed comparison of the first node
byte against BITPIECE (98 / 0x62). The actual pointer/tag and caller/allocation
path are not yet captured. This investigation is #267; do not remove assertions,
patch the original source or assume a compiler cause without tracing it.
The optional NeXTdimension import failures remain independently tracked in #266.

The full-resolution framebuffer remained the console; an initially misleading
low-detail preview does not establish rendering. Installed ps also reports a
kernel nlist mismatch/Bad system call, so its empty process listing establishes
no readiness. `STARTUP-RESULT.json`, `startup-callsite.txt`, the exported startup
logs/probe scripts and screenshots preserve these limits. All owned headless
QEMU/NBD processes were stopped and host-visible cleanup was verified. Actual
server startup, rendering, events, listener/client and desktop gates remain open.
