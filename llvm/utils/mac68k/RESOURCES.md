# Source-controlled classic Macintosh resources

`llvm-mac68k-rez` is a clean-room compiler and decompiler for deterministic
raw-data resource declarations. It turns reviewable UTF-8 source into a classic
resource fork without requiring Rez, MPW, Retro68, or an Apple SDK.

The first language slice is intentionally small and lossless. It can represent
any resource type, signed ID, name, attributes byte, and payload. Higher-level
resource templates for menus, dialogs, controls, icons, and version records can
be layered on this raw form without changing the resource-fork serializer.

## Link source directly

The normal Clang final link can compile and merge resource source in one step:

```sh
clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-source,$PWD/Resources.r \
  -Wl,--mac68k-input-resource-source,$PWD/MoreResources.r \
  main.c -o Application.bin
```

`--mac68k-input-resource-source` is repeatable. All supplied source files are
compiled into one deterministic fork before it is merged with any repeatable
`--mac68k-input-resource-fork` inputs. Duplicate resource keys and collisions
with generated records such as `CODE 0`, `CODE 1`, extension `CODE` segments,
and `SIZE -1` are errors.

Resource source is a final-application input and is rejected with `-r` or
`--relocatable`, because an ELF partial link has no resource-fork packaging
stage.

## Standalone compile and link

The compiler remains available separately for build systems that want an
explicit `.rsrc` intermediate:

```sh
llvm-mac68k-rez compile Resources.r MoreResources.r \
  -o Application.rsrc

clang --target=m68k-apple-classic \
  -Wl,--mac68k-input-resource-fork,$PWD/Application.rsrc \
  main.c -o Application.bin
```

The final linker preserves resource type, signed ID, name, attributes, and
payload regardless of whether the input began as source or a raw fork.

## Raw-data syntax

A declaration starts with `data`, a four-byte MacRoman type, and a signed
16-bit resource ID:

```rez
data 'STR ' (128, "Greeting", purgeable, preload) {
    $"0548656C6C6F"
};

data 'ICON' (128, locked) {
    $"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"
    $"00000000000000000000000000000000"
};
```

Adjacent data literals are concatenated. A hexadecimal literal begins with
`$"` and may contain whitespace or underscores. Ordinary quoted strings append
MacRoman bytes and support these escapes:

```text
\0 \a \b \f \n \r \t \v \\ \" \' \xNN
```

A backslash followed by a source newline is a line continuation. Source files
are UTF-8; literal characters must be representable in MacRoman. `\xNN`
escapes can represent every byte regardless of its character mapping.

The recognized symbolic attribute bits are:

| Spelling | Bit |
|---|---:|
| `sysheap` | `0x40` |
| `purgeable` | `0x20` |
| `locked` | `0x10` |
| `protected` | `0x08` |
| `preload` | `0x04` |
| `changed` | `0x02` |

Use `attributes(0xNN)` or `attrs(0xNN)` to preserve any other bits. Symbolic and
raw attributes are ORed together. `#`, `//`, and `/* ... */` comments are
accepted.

## Decompile and round-trip

Decompile an arbitrary raw resource fork into canonical source:

```sh
llvm-mac68k-rez decompile Application.rsrc \
  -o Application.r
```

Without `-o`, canonical source is written to standard output. The decompiler:

- sorts declarations by type and signed ID;
- emits all payload bytes as uppercase hexadecimal;
- preserves names and all attribute bits;
- uses ASCII escapes for non-ASCII MacRoman bytes;
- wraps payloads at 32 bytes per source line.

Compiling the canonical output recreates a byte-identical resource fork when it
was produced by this toolchain's deterministic serializer.

## Current boundary

This is the complete lossless raw-data layer, not yet the full historical Rez
language. It deliberately does not implement includes, macro preprocessing,
`type` templates, arithmetic expressions, or typed constructors such as
`MENU`, `DLOG`, `DITL`, `WIND`, and `vers`. Those can be added incrementally on
top of the same parser and serializer; arbitrary prebuilt resources already
round-trip through `data` declarations today.
