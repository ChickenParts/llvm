# Classic Macintosh API/ABI database

`catalog.json` and the reviewed module fragments under `catalog.d/` are the
versioned sources of truth for the redistributable compatibility SDK. They
store normalized interface facts rather than rewritten copies of historical
headers.

The same records generate:

- compatibility headers such as `include/MacTypes.h`, `include/Memory.h`, and
  `include/Resources.h`;
- concise Markdown references, including `API_REFERENCE.md` and the per-manager
  documents under `api/generated/`;
- machine-readable ABI manifests under `api/generated/`;
- C and C++ ABI conformance sources.

Run the bootstrap catalog generator with:

```sh
llvm-mac68k-api validate
llvm-mac68k-api check
llvm-mac68k-api generate
```

Large manager surfaces use deterministic split modules so reviews do not need
to replace one giant JSON file. For example, the Resource Manager is checked
and generated with:

```sh
python3 api/modulegen.py --root . --module Resources validate
python3 api/modulegen.py --root . --module Resources check
python3 api/modulegen.py --root . --module Resources generate
```

A module index names exactly one type fragment, any number of routine
fragments, and all generated outputs. The generator validates type widths,
Pascal stack order, argument/result slot widths, trap words, references, and
output freshness before emitting the header, documentation, and prose-free ABI
manifest. The split representation is an implementation detail: all generated
artifacts derive from one normalized module model.

`check` is the CI mode. It validates the semantic database and fails when any
checked-in header, document, manifest, or conformance source differs from
deterministic generation.

## Semantic boundary

The Clang-driven importer in `mac68k_importer/` reads user-supplied Universal
Interfaces or MPW C headers under an explicit System/CPU profile. It emits a
separate normalized import document for review; it never edits the checked-in
catalog automatically. Run it from a source tree with:

```sh
llvm/utils/mac68k/llvm-mac68k-import import \
  --sdk-root /path/to/Interfaces/CIncludes \
  --profile system7-m68000 \
  /path/to/Interfaces/CIncludes/Memory.h \
  -o imported/Memory.json
```

A normal toolchain installation exposes `llvm-mac68k-import` in `bin`. The
installed `api/` payload retains the importer package, profile database, module
generator, catalogs, and reference documentation. See
[IMPORTING.md](IMPORTING.md) for the record format, profile handling, and SDK
comparison workflow.

Importers retain only normalized interface requirements:

- public names and aliases;
- exact scalar widths and signedness;
- record fields, offsets, sizes, and alignment;
- function and callback types;
- calling conventions;
- trap words and dispatcher selectors;
- register parameter and result locations;
- Pascal stack argument and result-slot locations;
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
- `Str255` is a length-prefixed object, not a C string;
- `ResType` is a big-endian four-character code, not a four-byte C string.

A later `mac68k/` convenience layer can add safer C23 and C++ wrappers without
changing the exact compatibility ABI.

## Documentation

Catalog entries contain concise original summaries and stable reference IDs.
The generators emit short header comments, manager references, and searchable
ABI manifests from the same records. Detailed behavioral material cites the
appropriate volume and section of *Inside Macintosh* rather than copying
historical prose.

Provenance records carry source package, profile, declaration identity, and
content hashes so normalized facts can be re-audited against a user-supplied
historical SDK.
