# Importing historical Macintosh interfaces

`llvm-mac68k-import` turns user-supplied Universal Interfaces or MPW C headers
into deterministic, prose-free API/ABI records. It is an audit and bootstrap
tool: imported records are reviewed and merged into `api/catalog.json`, which
then generates the redistributable compatibility headers, documentation, and
conformance tests.

The importer does not copy comments, formatting, declaration order, header
guards, include topology, or helper-macro implementations. It retains only
interoperability facts:

- public declaration names and normalized C types;
- records, fields, offsets, sizes, and alignments reported by Clang;
- enum constants;
- Pascal versus C calling convention;
- `#pragma parameter` input and result registers;
- inline 68K words, A-trap words, and recognizable dispatcher selectors;
- source file identities and SHA-256 hashes;
- the exact import profile and Clang version.

## Importing a header

The original SDK remains outside the LLVM checkout:

```sh
llvm-mac68k-import import \
  --sdk-root "$HOME/SDKs/UniversalInterfaces-2.2/Interfaces/CIncludes" \
  --profile system7-m68000 \
  "$HOME/SDKs/UniversalInterfaces-2.2/Interfaces/CIncludes/Memory.h" \
  -o imported/Memory.json
```

The default target is `m68k-apple-classic`. During importer development, a
frontend-only test can override it with `--target` without changing the profile
facts stored in the output.

Additional SDK include roots and profile corrections are explicit:

```sh
llvm-mac68k-import import \
  --sdk-root "$SDK" \
  -I "$SDK/../Shared" \
  -D OLDROUTINENAMES=1 \
  --profile system7-m68020 \
  "$SDK/MacMemory.h"
```

## Output model

The import document is sorted by semantic name and contains four declaration
sets:

```text
typedefs
records
enums
routines
```

A register trap such as `NewPtr` is represented approximately as:

```json
{
  "name": "NewPtr",
  "return_type": "Ptr",
  "parameters": [
    {
      "name": "byteCount",
      "type": "Size",
      "register": "d0"
    }
  ],
  "calling_convention": "pascal",
  "abi": {
    "kind": "register-trap",
    "return_register": "a0",
    "inline_words": ["0xA11E"],
    "trap_words": ["0xA11E"]
  }
}
```

A sequence such as `THREEWORDINLINE(0x3F3C, 0x001D, 0xA88F)` retains all three
words, identifies `0xA88F` as the A-trap, and records `0x001D` as a stack-word
dispatch selector. Low-memory accessors with no A-trap are retained as inline
sequences rather than being mislabeled as ROM traps.

## Comparing SDK releases

```sh
llvm-mac68k-import compare imported/Memory-2.2.json \
  imported/MacMemory-3.4.json -o imported/Memory.diff.json
```

The comparison reports added, removed, and semantically changed declarations.
It intentionally ignores input ordering and JSON formatting.

## Compatibility prelude

Universal Interfaces uses compiler-specific declaration macros. The importer
injects a declarations-only prelude that maps `pascal` and
`ONEWORDINLINE` through `SIXWORDINLINE` to temporary Clang annotations. The
annotations exist only while parsing and are decoded into normalized ABI data.
They are not emitted into generated SDK headers.

The prelude can be inspected with:

```sh
llvm-mac68k-import print-prelude
```

Unsupported or ambiguous constructs produce diagnostics. By default, any error
diagnostic aborts the import rather than guessing. `--allow-errors` exists only
for exploratory catalog work; such output must not be merged automatically.
