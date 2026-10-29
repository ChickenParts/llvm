# Original NeXTSTEP WindowServer source overlay

This overlay stages the pinned NeXTDPS ps-45.8 sources and builds them without
rewriting C, headers, or assembly. Original source, libc startup inputs, kernel
headers, compiler headers, and the NeXTSTEP 3.1 SDK are read-only inputs. Staging
records hashes for each copied consumer input and rejects changes from the
pinned manifest. Removed source-adapter and diagnostic cache options fail
configuration instead of silently reapplying old transformations.

Configure a dedicated Ninja build under `/mnt/build/llvm`:

```sh
cmake -S llvm/utils/nextstep/windowserver \
  -B /mnt/build/llvm/windowserver-original -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE=$PWD/llvm/utils/nextstep/windowserver/cmake/NeXTSTEPToolchain.cmake \
  -DNEXT_BUILD_STAGE=DEVELOP \
  '-DCMAKE_C_FLAGS=-fgnu-lvalue-casts -fgnu-import-reinclude -fgnu-static-redecl -fnext-pointer-target-qualifier-compat -fgnu-block-scope-static-function-decl -fgnu-object-redecl-qualifiers' \
  '-DCMAKE_ASM_FLAGS=-mllvm -m68k-register-prefix-optional'
ninja -C /mnt/build/llvm/windowserver-original nextstep-windowserver-stage
ninja -C /mnt/build/llvm/windowserver-original nextstep-windowserver-archives
ninja -C /mnt/build/llvm/windowserver-original nextstep-windowserver-manifest-tests
```

The explicit compiler flags select the bounded historical GNU/NeXT language
rules and bare-register assembly policy. They do not rewrite inputs or suppress
diagnostics; genuine source/SDK mismatches still stop the archive target.
See [CompilerCompatibilityResults.md](../CompilerCompatibilityResults.md) for
validated objects and remaining limits.

`nextstep-windowserver-stage` copies exact manifest-pinned source bytes into
the build tree. The assembly inputs keep their original lowercase `.s` names;
the LLVM assembler receives their original Sun-style syntax. `nextstep-windowserver-archives`
therefore reports unsupported language or assembler constructs directly. It
does not translate or patch inputs. The host `csh` operator-table generator is
optional; when absent, the manifest-pinned generated files are staged and the
status records that the generator was unavailable.

`nextstep-windowserver-sdk-event-abi` is a separate, non-`ALL` compile-only
check of pinned public SDK declarations. It does not alter the source stage or
product archive targets. `nextstep-windowserver-develop-ps` uses the pinned
original prebuilt `pscrt0.o`; it does not claim to rebuild that startup object
from source. The target still depends on successful original-source archives.

Native source-linked interpreter bootstrap, original PS.VM generation and
arithmetic restore are qualified through the standalone
[native VM workflow](native-vm/README.md). Full WindowServer startup, rendering
and client behavior remain separate acceptance gates. Historical transformed
builds remain outside the source-preserving contract. See
[`docs/SourcePreservation.md`](docs/SourcePreservation.md) for the removed
transformations and current compile blockers.

### Experimental approved font source repairs

`NEXT_ENABLE_APPROVED_CACHEIMPL_REPAIR` and
`NEXT_ENABLE_APPROVED_FONTSHOW_REPAIR` independently select the two exact
approved repairs. Both default to OFF. The original staging remains unchanged;
selected derived C files are verified against pinned original, patch, and result
SHA-256 values and compiled separately. The archive sources are never modified.
The provenance and link receipts pin each selected source, patch, and derived
identity; link validation rechecks those identities alongside the unchanged
original-source manifest. Target runtime qualification remains open; no server
or guest runtime acceptance is claimed. The unrelated mouse and trace proposals are not selected.

With both profiles enabled, `ninja -C BUILD nextstep-windowserver-repair-behavior-tests`
compiles extracted source functions into a host fixture with bounded stubs. It
checks displaced-entry cleanup, oversized-entry data ownership, and full matrix
storage through the flush call. Separate runs substitute each original call as
a negative control. The fixture does not execute the target server.
