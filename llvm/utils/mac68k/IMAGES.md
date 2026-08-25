# HFS Standard deployment images

`llvm-mac68k-image` places a packaged classic Macintosh application in a new
HFS Standard volume. It can emit either the raw volume bytes used by emulators
or a tagless Disk Copy 4.2 image for vintage disk-image tools.

The image stage is deliberately above compilation and linking:

```text
ELF objects and archives
        ↓
classic application resource fork / transport container
        ↓
HFS Standard volume
        ↓
optional Disk Copy 4.2 wrapper
```

It does not change the M68k ABI or replace ELF as the object format.

## Creating images

Any container understood by the Mac68k toolchain can be used as input,
including MacBinary II/III, AppleSingle, AppleDouble, BinHex 4.0, and a raw
resource fork:

```sh
llvm-mac68k-image create Hello.bin \
  --size 800k \
  --volume-name "Hello Disk" \
  -o Hello.dsk

llvm-mac68k-image create Hello.hqx \
  --size 1440k \
  --volume-name "Hello Disk" \
  --format dc42 \
  -o Hello.image
```

The output contains one root-level `APPL` file with an empty data fork and the
exact application resource fork. Finder creator and flag metadata are retained.
The application filename defaults to the name stored by its input container and
can be overridden with `--file-name`.

Recognized size aliases are `400k`, `720k`, `800k`, `1440k`, and `1.44m`.
Explicit byte sizes are accepted for raw HFS output when they are at least 400K
and divisible by 512. Disk Copy output is restricted to the four recognized
floppy geometries so its encoding and format bytes cannot silently disagree
with the payload.

## Verification

The verifier auto-detects the Disk Copy 4.2 header, validates its sizes and
rotate-add checksums, reads the HFS catalog, and reports the application and
resource-fork metadata:

```sh
llvm-mac68k-image verify Hello.dsk
llvm-mac68k-image verify Hello.image
```

The writer also performs the same HFS read-back verification before it writes an
output file.

## Reproducibility

When `SOURCE_DATE_EPOCH` is set, the HFS volume and application timestamps use
that instant converted to the Macintosh 1904 epoch. Without it, timestamps are
zero rather than the host clock. Identical inputs and options therefore produce
byte-identical images.

## Bootability and system software

These are application deployment volumes, not System disks. They intentionally
contain no Apple ROM, System Folder, Finder, proprietary SDK material, or boot
blocks. A bootable image can be produced later by adding legitimately obtained
System software to the same HFS volume-building layer.

## Implementation

The in-memory HFS reader/writer is vendored from `machfs` 1.3 at upstream commit
`4f554286e6f5276a5b4d6d76f64fcecce31f1c26` under its MIT license. The LLVM
wrapper disables machfs features which need its separate resource package:
native-folder synchronization, aliases, Desktop files, and boot-block
extraction. LLVM's own resource compiler and serializer provide the application
resource workflow.
