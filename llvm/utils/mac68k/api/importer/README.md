# Universal Interfaces semantic importer

`mac68k_api_import.py` is the first executable stage of the classic Macintosh
C → semantic ABI → generated C pipeline. It reads a user-supplied historical
header with Clang and writes a deterministic JSON import record.

The import record retains only interface requirements:

- public declaration names;
- normalized types and callback signatures;
- record fields, sizes, alignments, and offsets reported by Clang;
- enum values;
- Pascal versus C calling convention;
- active `#pragma parameter` register assignments;
- inline instruction words and the final A-trap word when present;
- target/profile definitions and a SHA-256 source fingerprint.

It does **not** retain comments, whitespace, formatting, header guards, original
include structure, or declaration order. Declarations are sorted by semantic
kind and name. The generated import is an auditable intermediate—not a copy of
the source header and not yet the reviewed public SDK catalog.

## Importing a header

A historical SDK remains outside the LLVM tree. Point the importer at it:

```sh
python3 llvm/utils/mac68k/api/importer/mac68k_api_import.py import \
  /path/to/UniversalInterfaces/2.2/Interfaces/CIncludes/Memory.h \
  -I /path/to/UniversalInterfaces/2.2/Interfaces/CIncludes \
  --clang build/bin/clang \
  --target m68k-apple-classic \
  --profile system7-m68000 \
  -o Memory.import.json
```

The built-in profiles are:

- `system6-m68000`;
- `system7-m68000`;
- `system7-m68020`.

Profile macros can be overridden explicitly:

```sh
-DOPAQUE_TOOLBOX_STRUCTS=1
-DOLDROUTINENAMES=1
--clang-arg=-Wno-deprecated-declarations
```

The importer creates a temporary translation unit and compatibility prelude. It
uses three Clang views of the same active profile:

1. JSON AST for declarations and canonical types;
2. complete record-layout output for sizes, alignments, and field offsets;
3. preprocessed source for active inline words and `#pragma parameter` data.

This avoids attempting to parse C with regular expressions. The small source
scanner is limited to metadata Clang's JSON AST does not currently expose.

## Validation and comparison

```sh
python3 mac68k_api_import.py validate Memory.import.json

python3 mac68k_api_import.py compare \
  Memory-2.2.import.json \
  MacMemory-3.4.import.json \
  -o Memory.diff.json
```

The comparison is semantic. It reports declarations added, removed, or changed
without treating source reordering or formatting as an API difference.

## Review and catalog merge

An imported file is deliberately not merged automatically. Historical SDK
versions disagree, some declarations are CFM/Carbon-only, and register glue may
need target-specific correction. The intended workflow is:

```text
historical C header
      ↓
normalized import JSON
      ↓
semantic diff across SDK versions/profiles
      ↓
reviewed catalog entry with concise original documentation
      ↓
compatibility headers + ABI manifest + generated reference docs + tests
```

A later tranche will add a catalog merge command and importer profiles for the
full Universal Interfaces macro surface. This initial stage already makes
Memory, Resource, Event, QuickDraw, Window, and Menu Manager extraction
repeatable and testable without redistributing the original SDK.
