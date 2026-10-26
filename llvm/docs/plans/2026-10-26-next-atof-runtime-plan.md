# Original atof runtime qualification plan

**Goal:** Make the two unchanged original atof providers available through
guarded maintained Ninja targets and qualify their direct exported-function
behavior on the pinned source-kernel guest. #217 remains the larger tracker;
#254 is an original-source finding, not authorization to repair it.

**Architecture:** Follow ResidualDefaultsTargets.cmake's default-off provider
pattern, common/soft-float C policy, native CPP/MC assembly and identity/output
guards. Keep the authored numeric fixture separate from original providers.
Use existing qualified raw runtime/CSU/builtins and a new disposable guest child
overlay; do not reconfigure the shared compiler or change original inputs.

**Execution:** Independent module implementation and root numeric/guest work;
root review and tests precede committing the implementation. Push every commit.

- [x] Add `original/AtofTargets.cmake`, included by `original/CMakeLists.txt`.
  Option `NEXT_ENABLE_ORIGINAL_LIBC_ATOF` defaults OFF and adds
  `nextstep-original-libc-atof` plus `nextstep-test-original-libc-atof`.
  Compile original next/gen/atof.c with existing common/soft-float policies at
  selected O0/O1; preprocess original _pdfptodbl.s with its original STD recipe
  and assemble natively. Emit a two-object JSON inventory. Do not add an archive,
  injected declarations, new compatibility modes or source translations.
- [x] Add `original/libc-atof-manifest.txt`, `check-libc-atof.rb` and
  `test-libc-atof.rb` using the existing provider guard conventions. Pin the
  two original sources, actual Makefile and relevant original/kernel/SDK
  headers. Reject changed bytes, missing inputs, source/output overlap and
  output symlink escapes. Validate actual object ownership with native nm:
  `_atof` and `__pdfptodbl`, with ordinary local packmantissa allowed.
  Mutation checks must exercise source drift and output escape rather than
  merely mirror the implementation. Verify option-OFF configure separately.
- [x] Add `original/libc-atof-smoke.c`: call exported `(atof)` through its real
  original declaration, bypassing the stdlib macro. Check exactly representable
  zero/signed zero, signed integers, fractions, exponent notation and infinity
  bits without assuming decimal rounding beyond these cases. Isolate positive
  and negative exponent-overflow controls in a separate invocation so #254
  does not conceal ordinary conversion results. Print actual binary64 words
  and errno, and return failure if either sign disagrees with expectation.
- [x] Root-build maintained object targets and fixture at O0 and O1. Link each
  fixture using those actual two objects and qualified raw runtime, raw CSU
  and matching compiler builtins. Require zero undefined symbols for executables
  and retain command/input/object/program hashes. Preserve historical warnings.
- [x] Validate the retained baseline and new programs in a single owned
  headless source-kernel guest using the already pinned ROM/QEMU/kernel/parent
  profile. Capture O0/O1 normal and overflow exits independently. Extract and
  rehash programs/results; verify kernel/parent identities and stop the guest.
  If packed-decimal execution fails, preserve evidence and investigate the
  compiler/emulator boundary without substituting strtod or changing sources.
- [x] Review the module independently, record exact build and guest outcomes
  in overlay README and qualification ledger, and update #217/#254. Integrate
  tested work by rebasing to metachicken, coordinating with the shared-build
  PowerPC owner. This overlay change alone needs no compiler rebuild.

Initial host-only evidence and exact source hashes are in
`2026-10-26-next-atof-provider-qualification.md`. Evidence for this batch stays
under `/mnt/build/llvm/next217-atof-20261026/`. No paid Patty allowance is assumed.

## Measured acceptance

Implementation and fixture commit `1c7faf25be6f` passed independent module
spec/quality review. Agent and root O0/O1 provider targets pass; each mutation
suite has 9 tests / 29 assertions. Root's default-OFF configure succeeds without
kernel-root input and exposes no atof targets. Three actual included headers
are pinned: original ctype.h/stddef.h and kernel sys/errno.h; these two units do
not include SDK headers. The SDK root remains an explicit guarded input.

Root compilation/link commands and input hashes are retained in `root-builds.json`,
`fixture-commands.json`, `program-inputs.json` and `host-program-validation.json`.
The fixture uses the already-qualified #170 header mode for libc.h; provider
sources need no new mode. Actual maintained target objects are used in the two
executables; both have zero undefined symbols and export atof/helper. The
fixture references `_atof` and does not reference `_strtod`.

```sh
ninja -C /mnt/build/llvm/next217-atof-20261026/root-o0 \
  nextstep-original-libc-atof nextstep-test-original-libc-atof
ninja -C /mnt/build/llvm/next217-atof-20261026/root-o1 \
  nextstep-original-libc-atof nextstep-test-original-libc-atof
ninja -C /mnt/build/llvm/next217-atof-20261026 -f fixture.ninja
ninja -C /mnt/build/llvm/next217-atof-20261026 -f programs.ninja
```

Five guest invocations completed: retained baseline exit 0, both ordinary
fixtures exit 0, and the two isolated overflow controls exit 32. Each ordinary
fixture passes twelve exact bit-pattern/errno checks, including packed-decimal
conversion, signed zero and exactly representable fractions/exponents. No
arbitrary decimal rounding, subnormal, full range or complete API conformance
is claimed. Both controls execute and report both signs independently: positive
overflow returns `fff0000000000000`, negative overflow `7ff0000000000000`, with
errno 34. This confirms the original source finding #254; no repair is applied.

The copied retained baseline and both actual transferred executables were
rehashed after read-only NBD/UFS extraction. All five stderr files are empty;
the guest exit ledger and complete case output are validated in
`results-final/validation.json`. The extraction validator handles the original
NeXT tar's zero-length, slash-suffixed directory header with regular-file type.
An initial unsupported `mount -u` command was rejected by the original mount
tool; the booted filesystem was already writable, and transfer/execution used
the existing accepted profile without a mount workaround.

Pins and hashes:

- O0 executable: `9a86a00a6c12d7c1a147e9ffc01dd9f9d3c929edc20a5259677c3a31bd172fae`
- O1 executable: `043ef115b0d6cd2b9f3ec535606533505432a9c78411eb3d423f6babdf34c7bb`
- Result tar: `3945f43f7818047bbc6d8ee5083715084df5f14b617090245b6a084709188c86`
- Source-kernel: `81f49bb723a2a27f63a6d70111d877669c8b3dc0ff6611f64a81275d8e87ff26`
- Unchanged parent: `bd3588ccb55dd726e2867be4f3ff9ccb286e4cc5124c14df5d43f6a2ac497293`

The owned headless guest stopped after extraction; the host-visible process
check found no QEMU left running. Archived sources remain unchanged. Compiler
and emulator were not rebuilt. The larger #217 passwd and historical archive
profile/ordering/index/indr work remains open.

Canonical integration was rebased and pushed at `0748b30eed0f`. The shared-source
overlay update was handed to the PowerPC coordinator for its next quiescent
window; no compiler binary rebuild is required for these changes. This handoff
does not claim that the shared-source checkout has already advanced.

The four debug-server callback names in the force-loaded diagnostic pool all
come from malloc_server.o. Historical STD/PROF gen recipes remove debug_malloc.o
but retain the dispatcher member; ordinary archive extraction need not pull it.
Both numeric executable link traces omit malloc_server.o and resolve fully.
Keep the optional debug-server qualification separate rather than treating the
force-load inventory as proof that ordinary static programs need four stubs or
that the original archive recipe should be changed.
