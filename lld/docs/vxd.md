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
The linker also recognizes `DISCARDABLE`, `NONDISCARDABLE`, `LOCKED`,
`RESIDENT`, `SHARED`, and `CONFORMING`. Data objects, including read-only
data, are marked shared for compatibility with the Windows 95 loaders.
Writable code objects in dynamic drivers are also marked shared.

## Relocations and resources

The linker preserves absolute references to sections as LE offset fixups.
It resolves relative references within each LE object at link time and
emits self-relative fixups for references across objects.

An `IMPORTS` entry such as `local=PROVIDER.Procedure` or `local=PROVIDER.7`
emits an LE import by name or ordinal. Conventional LE import resolution
requires support from the loader. VxD `INT 20h` service calls use their
separate service-number ABI.

A standalone `.res` input can contain a numeric version resource with ID 1.
The linker converts Unicode version strings to the legacy Windows-1252
format and diagnoses text that cannot be represented. The resource's file
version is separate from the versions in the DDB.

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

Build `basic.s` with `dynamic.def` and compile the client with
`-DBASIC_VXD` for a one-object loader control. It returns its relocated
descriptor and control addresses on each call. Use `-DCOPY_FROM_FLOPPY`
to have the client copy the image from `A:` to `C:` before opening it.

For the retail Windows 95 boot-time gate, build the ordinary static fixture
as `LLDVXD.VXD`, copy it into the Windows `SYSTEM` directory, and add
`device=LLDVXD.VXD` under `[386Enh]` in `SYSTEM.INI`. Build the Win32 client
with `-DSTATIC_VXD` and run it after Windows starts. The QEMU Pentium guest
used `-icount shift=5,align=off,sleep=on` to boot the retail test disk reliably.

For the Chicago boot-time gate, assemble `control.s` with
`llvm-mc --defsym=LE_GUEST_TRACE=1`, compile `service.c` with
`-DLE_GUEST_TRACE`, and build the static image. Add `device=C:\LLDVXD.386`
in `[386Enh]` on a disposable Chicago test disk. Capture QEMU debugcon
port `0xe9`. The `LLD-VXD` line gives the service value, data address,
BSS address, control address, and invocation count in that order.

## Qualification

The Chicago boot-time gate returned `0x37c048bf` with data at
`0xd0017060` and `0xd0017040` on two boots. Retail Windows 95 OSR2
returned the same value through `DeviceIoControl` with the full dynamic
fixture's data at `0xc114d208` and `0xc114b19c`. Both retail runs
reported invocation counts of 1, 2, and 1 after close and reopen.
The dynamic fixture SHA-256 was
`75d158dbc862675cd56e6ecd8d89d0183e4bbcfff0885e02e3f5ce03cc77815f`.

On two retail Windows 95 OSR2 cold boots, the full static fixture passed
all startup phases and returned the same value through `DeviceIoControl`.
Its data moved from `0xc0325690` to `0xc0325810` when another static driver
loaded first. The service reported counts of 1, 2, and 3, confirming that
it stayed resident across close and reopen. The static fixture SHA-256 was
`fdcfc5575cb7d668521947987247e55700379ecff37d6859997cd56cc1f51e88`.

The retail loader controls accepted read-only and writable data objects
with the LE shared flag set. Both kinds of object were rejected without it.

The LE import test checks module and procedure name tables and both types
of fixup records. On Windows 95 OSR2, the provider and import-free control
loaded successfully. Name-only dependents failed to open with Win32
error 2, including tests with uppercase import names and a resident export
name. Dependents with 8-bit and 16-bit ordinals opened, but their
relocated addresses differed from the provider's actual export address.
Chicago reported two unresolved fixups and declined to start the image
that used both LE import forms.

Chicago's standalone `VIP.386` passed normal boots with an NE2000, an
RTL8139, and both adapters together. The external VxD registered before
the readiness check, and ping passed with cross-adapter return routing.
Its `INT 20h` service calls worked in both directions. See
[#359](https://github.com/ChickenParts/llvm/issues/359) for the exact
build inputs and acceptance results.
