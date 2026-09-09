# Classic Macintosh format strategy

The classic Macintosh target deliberately uses different formats at different
stages. No single historical format is suitable for the entire modern LLVM
pipeline, and making Clang emit a legacy object format would discard LTO, LLD,
DWARF, archives, and ordinary LLVM inspection tools for no runtime benefit.

## Required and implemented formats

### LLVM IR and bitcode

Clang, optimizers, and LTO use normal LLVM IR and bitcode. No classic-Mac
container is involved at this stage.

### Big-endian ELF32/M68k relocatable objects

Compilation emits standard ELF32/M68k `ET_REL` objects. Relocatable partial
links also remain ELF. Static libraries are deterministic Unix archives
containing ELF objects or LLVM bitcode.

This keeps `llvm-ar`, `llvm-nm`, `llvm-objdump`, `llvm-readobj`, CMake, Ninja,
and LTO directly useful. A second primary object or archive format is not
needed for LLVM-native source builds.

### Linked ELF staging images

LLD produces host-side ELF32/M68k `ET_EXEC` images whose relevant VMAs start at
zero. Static relocation records are retained.

The resident image contains startup, code, constants, writable data, BSS, and
C/C++ initialization state. Extension images are separately linked pure-code
and read-only-constant images. The classic Macintosh never parses ELF; these
files are inspectable link products and symbol/DWARF sidecars.

### Classic Segment Manager executable resources

The final native application is a resource fork containing at least:

- `CODE 0`, the A5 sizing header and jump table;
- locked and preloaded `CODE 1`, the resident image;
- optional `CODE 2` and later near-model extension segments;
- `SIZE -1`, the application partition request.

Without a segment manifest, `CODE 0` contains one launch entry. With an explicit
manifest, jump-table order is:

1. the launch entry;
2. explicitly exported resident functions;
3. extension exports grouped by numeric segment ID.

Each `CODE` resource's four-byte header identifies its contiguous run of
jump-table entries. Resident and extension code call those entries through
A5-relative tail veneers. This supports resident-to-extension,
extension-to-resident, and extension-to-extension C calls without changing the
ordinary stack ABI.

Application resources such as `MENU`, `DLOG`, `DITL`, `STR#`, `ICN#`, `icl8`,
and private types are merged into the same fork. Names, signed IDs, attributes,
types, and payloads are preserved.

### Transport and filesystem representations

The same resource fork can be emitted as:

| Representation | Shape | Status | Primary use |
|---|---:|---|---|
| MacBinary III | one file | implemented; default | modern single-file transfer |
| MacBinary II | one file | implemented | older transfer tools |
| AppleSingle v2 | one file | implemented | fork plus Finder metadata |
| BinHex 4.0 / HQX | one text file | implemented | period transfer, mail, and archives |
| AppleDouble v2 | data file plus `._name` header | implemented by the packer | Unix/NFS-style paired files |
| raw resource fork | one byte stream | implemented | image builders and resource editors |

AppleDouble remains a packer output rather than a conventional Clang link
output because it inherently writes two paths. BinHex is a single-path Clang
and packer output. It carries the classic name, Finder type and creator,
Finder flags, data and resource forks, independent CRC-16 values, RLE90
compression, and HQX text armor.

These are transport or filesystem representations, not compiler object formats.

## Useful additions that are not compiler blockers

### HFS and disk-image output

Plain HFS volumes and Disk Copy 4.2/DC42 images would simplify emulator and
real-media deployment. They should consume the existing resource fork and
Finder metadata without changing code generation or linking.

### MPW object and library import

An MPW importer could make selected historical binary libraries available. It
should translate into the LLVM-native ELF world rather than make MPW the
primary Clang output. Historical modules may also encode ABI, initialization,
and segment-layout assumptions that require semantic adaptation.

### MacsBug and MPW symbols

The retained ELF already provides complete host-side symbols and DWARF.
MacsBug symbol resources or MPW-style symbol files would improve target-side
debugging but are symbol-export features, not required link formats.

### PEF / CFM-68K

Preferred Executable Format belongs to the later Code Fragment Manager model.
It should be a distinct System 7+/Mac OS 8/9 target with its own loader, import
model, runtime contract, and likely CPU baseline—not an option grafted onto the
current 68000 Segment Manager ABI.

### Mach-O

Mach-O is not a classic 68K Segment Manager executable format. Substituting it
for the well-supported ELF staging format would still leave the need to create
`CODE` resources and would reduce current host-tool compatibility.

## Executable-resource profiles are not object formats

Desk accessories, extensions, drivers, definition procedures, packages, and
HyperCard externals are executable resource profiles. Candidates include
`DRVR`, `INIT`, `cdev`, `WDEF`, `CDEF`, `MDEF`, `LDEF`, `PACK`, `XCMD`, and
`XFCN`.

They can continue to compile from ELF objects and archives. What changes is the
entry ABI, startup glue, permitted global state, resource type/ID, and packaging
policy.

## Remaining layout and runtime work

The important remaining gaps are semantic rather than missing file formats:

1. automated System 6/System 7 launch tests and HFS/DC42 deployment tooling;
2. automatic compiler/linker partitioning rather than explicit manifests;
3. a distinct far-model ABI and substantially larger jump tables;
4. unload/reload-safe procedure descriptors and address-taking;
5. segment-aware writable data, initialization, and destruction;
6. typed Rez templates and preprocessing above the implemented lossless raw-data
   resource compiler;
7. broader Toolbox ABI glue, callbacks, and executable-resource profiles;
8. floating-environment support and small hosted libc/libc++ profiles;
9. optional MPW imports, MacsBug/MPW symbols, and a separate CFM-68K/PEF target;
10. native LLVM host tools replacing the installed Python packaging pipeline.
