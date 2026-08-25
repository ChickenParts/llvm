# Classic Macintosh API/ABI database

`catalog.json` is the versioned source of truth for the redistributable
compatibility SDK. It stores normalized interface facts rather than a rewritten
copy of any historical header.

The same catalog generates:

- `include/MacTypes.h`;
- `include/MacTraps.h`;
- `API_REFERENCE.md`;
- `api/generated/abi_conformance.c`.

Run:

```sh
llvm-mac68k-api validate
llvm-mac68k-api check
llvm-mac68k-api generate
```

`check` is the CI mode. It validates the semantic database and fails when any
checked-in header, document, or conformance source differs from deterministic
generation.

## Semantic boundary

The Clang-driven importer in `mac68k_importer/` reads user-supplied Universal
Interfaces or MPW C headers under an explicit System/CPU profile. It emits a
separate normalized import document for review; it never edits `catalog.json`
automatically. Run it from a source tree with:

```sh
llvm/utils/mac68k/llvm-mac68k-import import \
  --sdk-root /path/to/Interfaces/CIncludes \
  --profile system7-m68000 \
  /path/to/Interfaces/CIncludes/Memory.h \
  -o imported/Memory.json
```

A normal toolchain installation exposes `llvm-mac68k-import` in `bin`. The
installed `api/` payload retains the importer package, profile database, and
reference documentation. See [IMPORTING.md](IMPORTING.md) for the record
format, profile handling, and SDK comparison workflow.

Importers retain only normalized interface requirements:

- public names and aliases;
- exact scalar widths and signedness;
- record fields, offsets, sizes, and alignment;
- function and callback types;
- calling conventions;
- trap words and dispatcher selectors;
- register parameter and result locations;
- constants and availability;
- bibliographic provenance.

They discard source comments, formatting, declaration ordering, header guards,
helper-macro implementations, and original include topology. Original headers
remain optional importer and conformance inputs and are not installed with this
toolchain.

## Type policy

The canonical database uses explicit ABI widths and alignments. Generated
compatibility headers preserve historical Macintosh names, but define them in
terms of modern fixed-width C types. Semantic types remain distinct even when
their storage matches:

- `Boolean` is a Toolbox byte, not `_Bool`;
- `Size` is a signed 32-bit byte count, not `size_t`;
- `Fixed` is signed 16.16 fixed point, not `float`;
- `Handle` is a pointer to a relocatable master pointer, not `void *`;
- `Str255` is a length-prefixed object, not a C string.

A later `mac68k/` convenience layer can add safer C23 and C++ wrappers without
changing the exact compatibility ABI.

## Documentation

Catalog entries contain concise original summaries and stable reference IDs.
The generator emits short header comments and a complete Markdown reference.
Detailed behavioral material should cite the appropriate volume and section of
*Inside Macintosh* rather than copying historical prose.

As the importer matures, provenance records will also carry source package,
profile, declaration identity, and content hashes so generated facts can be
re-audited against a user-supplied historical SDK.
