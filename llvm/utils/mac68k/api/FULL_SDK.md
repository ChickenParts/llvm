# Whole-SDK import and generation

The Macintosh compatibility SDK is generated as a whole. Manager-by-manager
catalogs remain useful reviewed overlays and regression fixtures, but they are
not the scaling strategy.

`llvm-mac68k-sdk` scans every selected C header, imports each header under the
same explicit classic 68K profile, merges duplicate declarations by semantic
identity, and writes one deterministic bundle:

```text
sdk.json
SDK_COVERAGE.md
headers/<historical path>.json
```

The import retains only interface facts: normalized types, record layouts,
enum values, active macros, public globals, record bitfields, calling
conventions, register pragmas, inline instruction words, A-traps, selectors,
availability profile, source identity, and hashes. It does not retain comments,
formatting, declaration order, header guards, or inactive preprocessor branches.

## Import Universal Interfaces 2.2 in one command

```sh
llvm-mac68k-sdk import \
  --sdk-root "$HOME/SDKs/UniversalInterfaces/2.2/Interfaces/CIncludes" \
  --profile system7-m68000 \
  -o build/mac68k-sdk/system7-m68000
```

The default scope contains no hand-maintained header allowlist: every `.h` file
is attempted. A header which does not parse under the non-CFM classic profile is
listed in `failed_headers`, and semantic collisions are preserved in
`conflicts`. The command writes the full report before returning failure, so a
single obscure manager cannot hide the rest of the SDK.

Parallel imports are deterministic:

```sh
llvm-mac68k-sdk import -j 12 --sdk-root "$SDK" -o imported/system7
```

Use `--allow-errors` only for exploratory snapshots. Release generation should
require zero failed headers, zero error diagnostics, and zero unresolved
semantic conflicts.

## Generate the entire compatibility mirror

```sh
llvm-mac68k-sdk generate imported/system7 \
  -o build/mac68k-sdk/generated
```

The generator writes:

```text
include/MacToolbox.h
include/<every historical header path>
runtime/toolbox_stubs.s
API_REFERENCE.md
UNSUPPORTED.md
generation.json
```

Each historical header is a deterministic forwarding header into the complete
semantic surface. Automatically bridgeable traps receive one assembly section
per routine so normal `--gc-sections` links retain only APIs that an application
uses. Active object-like and function-like compatibility macros are reconstructed
from the preprocessor profile after compiler and importer baseline macros are
subtracted. Public globals are emitted with C linkage. Declarations that need
more ABI knowledge remain named and explained in `UNSUPPORTED.md`; nothing
silently disappears.

## Profile comparison

The primary shipping profile is `system7-m68000`. The same sweep should also be
run for `system6-m68000` and `system7-m68020`. Comparing the three semantic
bundles supplies availability and CPU-profile differences without embedding
historical preprocessor machinery in generated headers.

## Coverage is a release gate

`SDK_COVERAGE.md` reports:

- every requested and successfully imported header;
- unique typedef, record, enum, routine, public-variable, and macro counts;
- routine ABI kinds (`stack-trap`, `register-trap`, `inline-sequence`,
  `external`, and others);
- failed headers and diagnostics;
- public-name conflicts across headers.

`llvm-mac68k-sdk generate` consumes `sdk.json` and emits the complete
compatibility header mirror, generated API reference, ABI generation manifest,
and one-section-per-routine trap bridge assembly. Any declaration that cannot
be generated without guessing remains visible in `UNSUPPORTED.md` rather than
disappearing from the API.
