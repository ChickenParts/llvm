# Linking Windows 9x virtual device drivers

`lld-link /MACHINE:X86 /VXD` links i386 Windows COFF objects and static COFF
libraries into a 32-bit Windows 9x Linear Executable (LE). Use `/OUT:` to name
the output. Both `.vxd` and `.386` are conventional extensions.

## Module definition

Export the device descriptor block (DDB) at ordinal 1. The DDB must be fully
initialized in a loadable section and contain the eight-byte device name.
The linker copies the requested device number and SDK version from the DDB
into the LE header. `LIBRARY` and `EXETYPE DEV386` declare a static driver.

```def
LIBRARY SAMPLE
EXETYPE DEV386
SEGMENTS
  _LTEXT PRELOAD NONDISCARDABLE
  _LDATA PRELOAD NONDISCARDABLE
  _ITEXT CLASS 'ICODE' DISCARDABLE
EXPORTS
  SAMPLE_DDB @1
```

Use `VXD SAMPLE DYNAMIC` in place of `LIBRARY SAMPLE` for a dynamic driver.
COFF section characteristics determine read, write, and execute permissions.
`CLASS` joins segments with compatible permissions, initialization, and
lifetime. `PRELOAD` places an object's pages ahead of the demand-loaded pages.
The linker also recognizes `DISCARDABLE`, `NONDISCARDABLE`, and `LOCKED`.

## Relocations and resources

The linker preserves absolute references to sections as LE offset fixups.
It resolves relative references within each LE object at link time and
emits self-relative fixups for references across objects.

An `IMPORTS` entry such as `local=PROVIDER.Procedure` or `local=PROVIDER.7`
emits an LE import by name or ordinal. Conventional LE import resolution
requires support from the loader. VxD `INT 20h` service calls use their
separate service-number ABI.

A standalone `.res` input can contain a numeric version resource with ID 1.
Its file version is separate from the versions in the DDB.

## Example

Compile or assemble each object for `i386-pc-windows-msvc`. VxD mode skips
PE entry-point and CRT inference. Use `/NODEFAULTLIB` to ignore COFF
default library directives.

```sh
clang --target=i386-pc-windows-msvc -ffreestanding -fno-stack-protector -march=i386 -c service.c -o service.obj
llvm-mc -triple=i386-pc-windows-msvc -filetype=obj ddb.s -o ddb.obj
llvm-mc -triple=i386-pc-windows-msvc -filetype=obj control.s -o control.obj
llvm-lib /OUT:devices.lib ddb.obj service.obj
lld-link /MACHINE:X86 /VXD /NODEFAULTLIB /DEF:static.def /OUT:LLDVXD.386 control.obj devices.lib
```

The fixtures in `lld/test/COFF/Inputs/vxd-guest/` include a register-convention
control procedure and a freestanding Win32 client. The client calls the device
with `DeviceIoControl` and writes `C:\VXDRESULT.BIN`. The report contains two
little-endian 32-bit words for the probe status and the Win32 error, followed
by three records of five words. Each record contains the result, the relocated
data, BSS, and control addresses, and the invocation count. A passing run
reports value `0x37c048bf` and counts of 1, 2, and 3 for a static driver,
or 1, 2, and 1 after a dynamic driver is closed and reopened with
delete-on-close.
