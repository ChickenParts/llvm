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
- [ ] Package the qualified executable and generated/unchanged resources. Execute
  the archived DEVELOP VMFLAGS, STREAMKEY, VERSION and makevm expression in a fresh
  child of the accepted source-kernel image. Do not substitute a host generator,
  SDK server, source patch, fabricated resource or preexisting PS.VM.
- [ ] Export the result and exact staged inputs from the stopped guest read-only;
  verify payload bytes before classifying success or the first failure. Stop and
  verify cleanup of owned QEMU/NBD processes.
- [ ] If generation fails, trace its first genuine error without editing original
  sources. Attribute setup, missing resources, source/runtime and compiler/emulator
  defects separately and update #98/#217 or a distinct issue only with evidence.
- [ ] Use the qualified experiment to define a maintained default-off CMake/Ninja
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
and copyright.cpp.log in the experiment directory. Guest generation remains
pending.
