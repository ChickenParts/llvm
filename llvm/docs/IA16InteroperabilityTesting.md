# IA-16 object and linker interoperability

LLVM self-readback is necessary but is not independent interoperability
evidence. Acceptance must exercise equivalent fixtures through multiple
producers and consumers and preserve the identity and version of every tool.

## Required producer/consumer combinations

Where supported and available, test:

1. LLVM ELF objects with LLD and GNU IA-16 binutils.
2. GNU IA-16 ELF objects with LLD and LLVM inspection/archive tools.
3. LLVM OMF objects with Open Watcom WLINK.
4. Open Watcom C/WASM objects and libraries with the LLVM/LLD path.
5. LLVM OMF objects with JWlink.
6. JWasm/UASM/MASM objects with the LLVM/LLD path.
7. LLVM objects mixed with Watcom and MASM-family objects.
8. Mixed-producer static libraries with member order permuted.
9. Objects copied, stripped, archived, extracted, and relinked by both LLVM and
   at least one foreign implementation.

## ELF contract

New GNU-interoperable IA-16 ELF uses the GNU convention based on ELF32
`EM_386`, with standard `R_386_8`, `R_386_PC8`, `R_386_16`, `R_386_PC16`,
`R_386_32`, and `R_386_PC32` plus GNU IA-16 segment relocations. A genuine
four-byte field must retain a four-byte relocation. Historical private LLVM
IA-16 machine identity may be accepted as input for compatibility but must not
be emitted as the default interoperable format.

Inspect e_machine, relocation number and width, addend semantics, section and
symbol tables, archive indices, and final linked bytes. Foreign linker success
alone is insufficient if the produced value is truncated or misplaced.

## OMF contract

Cover at least THEADR/LNAMES/SEGDEF/GRPDEF/PUBDEF/EXTDEF/COMDEF/COMDAT,
LEDATA/LIDATA, FIXUPP threads, aliases/weak externals where supported, and
MODEND. Validate:

- checksums and record lengths;
- one- and two-byte indices, including more than 127 externals;
- FIXUPP splitting under relocation pressure;
- offset, base/segment, self-relative, and 16:16 pointer locations;
- genuine OFFSET32 versus 16:16 POINTER distinction;
- communal and exact 64 KiB BSS data;
- initialized segments near the 64 KiB limit and rejection above it;
- segment names, classes, combine/alignment attributes, and groups;
- selective archive extraction and `--whole-archive` behavior.

## Evidence

For each matrix cell preserve source, preprocessed source where applicable,
assembly/IR, every object and archive, exact command, tool version/hash,
`llvm-readobj`/`llvm-objdump` output, foreign dumper output where available,
linker map, final image, and SHA-256. Record expected and actual relocation
identities and bytes.
