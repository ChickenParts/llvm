# Whole-SDK import and generation

The Macintosh compatibility SDK is generated as a whole. Manager-by-manager
catalogs remain useful reviewed overlays, documentation fixtures, and regression
tests, but they are not the scaling strategy.

`llvm-mac68k-sdk` scans every selected C header, imports each header under one
explicit classic 68K profile, merges duplicate declarations by semantic
identity, and emits a deterministic compatibility SDK. The default scope has no
hand-maintained manager allowlist: every `.h` file is attempted.

The pinned reference scope is Universal Interfaces 2.2 at revision
`328d38f2b72b2d4ceda30170eea32ca6b9de218a`, under
`2.2/Interfaces/CIncludes`. The primary shipping profile is
`system7-m68000`; `system6-m68000` and `system7-m68020` are comparison profiles.
Carbon, PowerPC CFM, and PEF are intentionally separate future targets rather
than conditional branches in the classic non-CFM 68K SDK.

## Build the entire SDK in one command

```sh
llvm-mac68k-sdk build \
  --sdk-root "$HOME/SDKs/UniversalInterfaces/2.2/Interfaces/CIncludes" \
  --profile system7-m68000 \
  -j 12 \
  -o build/mac68k-sdk/system7-m68000
```

The output contains both the normalized import and the generated toolchain
surface:

```text
system7-m68000/
  imported/
    sdk.json
    SDK_COVERAGE.md
    headers/<historical path>.json
  generated/
    include/MacToolbox.h
    include/<every historical header path>
    runtime/toolbox_stubs.s
    API_REFERENCE.md
    UNSUPPORTED.md
    generation.json
  build.json
```

`build` is strict by default. It writes the complete import report, then refuses
to generate a release SDK if any header failed, Clang emitted an error
diagnostic, or two public declarations have an unresolved semantic conflict.
Use `--allow-errors` only to produce an exploratory snapshot; the resulting
`build.json` records that the output is incomplete.

Import completeness and callable completeness are separate gates. A clean import
may still leave declarations in `UNSUPPORTED.md` when the generator lacks an
explicit source or ABI rule. Add `--fail-on-unsupported` to `build` when the
consumer requires every imported declaration to be emitted or bridged:

```sh
llvm-mac68k-sdk build \
  --sdk-root "$SDK" \
  --fail-on-unsupported \
  -o build/mac68k-sdk/system7-m68000
```

The generated output is retained for diagnosis, but the command returns failure
and `build.json` uses `generated-with-unsupported` rather than `complete`.

## Build every release profile in one command

```sh
llvm-mac68k-sdk matrix \
  --sdk-root "$HOME/SDKs/UniversalInterfaces/2.2/Interfaces/CIncludes" \
  -j 12 \
  -o build/mac68k-sdk/matrix
```

With no repeated `--profile`, `matrix` reads the primary and comparison profile
list from `sdk-scope.json`. It currently builds:

```text
system7-m68000
system6-m68000
system7-m68020
```

The matrix output contains one build directory per profile, plus:

```text
matrix.json
PROFILE_MATRIX.md
```

Those reports make System-version and CPU-dependent interface differences
machine-readable instead of reconstructing historical preprocessor machinery in
the generated headers. A repeated `--profile` selects an explicit subset. Pass
`--fail-on-unsupported` to make the matrix fail when any selected profile has a
nonempty unsupported ledger.

## Import and generation as separate audit stages

The stages remain available independently for debugging and reproducible review:

```sh
llvm-mac68k-sdk import \
  --sdk-root "$SDK" \
  --profile system7-m68000 \
  -o imported/system7-m68000

llvm-mac68k-sdk validate imported/system7-m68000

llvm-mac68k-sdk generate imported/system7-m68000 \
  -o generated/system7-m68000
```

`generate` also rejects incomplete bundles by default. Pass
`--allow-incomplete` only when inspecting what can be emitted from a broken or
conflicted import. Pass `--fail-on-unsupported` when a syntactically generated
SDK must also have an empty unsupported ledger.

## Semantic boundary

The import retains only normalized interface requirements:

- typedef and callback types;
- concrete and opaque records, unions, fields, bitfields, sizes, alignments, and
  offsets;
- enum values;
- active object-like and function-like compatibility macros;
- public global variables;
- C, Pascal, and register calling conventions;
- register pragmas and input/output registers;
- inline instruction words, A-traps, and dispatcher selectors;
- availability profile;
- source identity, locations, and content hashes.

It does not retain comments, formatting, declaration order, header guards,
inactive preprocessor branches, or historical helper-macro implementation.

## Generated compatibility surface

Every historical header becomes a deterministic forwarding header into the
complete semantic surface. Automatically bridgeable traps receive one assembly
section per routine so `--gc-sections` retains only APIs actually referenced by
an application.

The generator reconstructs active macros after subtracting compiler and importer
baseline definitions, emits public globals with C linkage, and preserves every
unbridgeable declaration in `UNSUPPORTED.md`. Nothing silently disappears.

The generated API reference, compatibility headers, trap runtime, unsupported
ledger, coverage report, and generation manifest all derive from the same
normalized database.

## Coverage is a release gate

`SDK_COVERAGE.md` reports:

- every requested, imported, and failed header;
- unique typedef, record, enum, routine, public-variable, and macro counts;
- routine ABI kinds, including `stack-trap`, `register-trap`,
  `inline-sequence`, and declaration-only external routines;
- compiler diagnostics;
- public-name conflicts across headers;
- aggregate source hashes.

A release-quality profile requires:

```text
failed_headers == 0
error_diagnostics == 0
conflicts == 0
```

Declarations listed in `UNSUPPORTED.md` are a separate engineering backlog: the
API facts are retained, but automatic source declarations or ABI bridges still
need an explicit rule. This keeps "entire API imported" distinct from "every
entry point automatically callable" without hiding either state. A fully
callable release additionally requires:

```text
generation.unsupported == 0
```

`--fail-on-unsupported` enforces that stronger condition for `build`, `matrix`,
and `generate`.
