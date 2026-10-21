# Original Mach runtime closure: compile, startup, and linker boundaries

Related: #140, #98, #215. Original libc sources remain unchanged. The selected
NeXTSTEP 3.1 SDK does not supply the older exact `port_enable`, `port_disable`
and `PORT_ENABLED` exports expected by the original WindowServer.

## Compile and raw static-link probe

The maintained toolchain compiles original
`libc-34.1/libc/mach/{compat.c,mach_data.c,mach_init.c}` as M68k GNU90 objects
without source changes. `compat_init` allocates the port set; original
`mach_init` calls it after task/bootstrap initialization; `mach_data` owns
the globals and points `mach_init_routine` at that initializer.

A small CMake/Ninja probe links those three objects, a minimal main checking
`PORT_ENABLED`, selected SDK crt0 and libsys_s, and compiler-rt. It does not
inject an initializer, add symbol aliases, suppress undefined symbols, or run
in a guest. The raw-object link succeeds, but is not runtime acceptance:

| Symbol | Link address/owner |
| --- | --- |
| `_mach_init_routine` | local original data, `0x4018` |
| `_PORT_ENABLED` | local original data, `0x4034` |
| `__mach_init_routine` | SDK fixed-VM import, `0x040102b0` |
| `__xxx_PORT_ENABLED` | SDK fixed-VM data, `0x040102a4` |

Disassembly of `start` shows it reads `0x040102b0` and calls that function
pointer. It bypasses the local original initializer. Therefore the missing
symbols appearing in an executable is insufficient: the original local
`PORT_ENABLED` is not established as initialized by startup.

The original static-libc recipe includes `IND_LIST` indirection, including
`_mach_init_routine`. The next static-route experiment must reproduce that
original archive/startup recipe and verify one coherent data/initializer
owner. A manually invented alias or a call inserted into the consumer would
not qualify. The current active original-source CMake project has no complete
Mach archive target; archived full-libc recipe files alone do not establish
that the recipe is configured or executable.

Probe project, binary and map:
`/mnt/build/llvm/next140-closure-20261021/probe-{src,build}`.
These artifacts are exploratory, not a supported runtime package.

## Fixed-VM shared-library emission is separately missing

The original shared-runtime route produces a matched `libsys_s.B.shlib` and
`libsys_s.a` import archive. Original mkshlib calls the link editor with
`-fvmlib`. Current LLD can consume historical FVMLIB imports, but does not
select `MH_FVMLIB` as an output type.

Independent minimal reproduction with shared compiler/linker `89418f755512`:

```asm
.text
.globl _start
_start:
  rts
```

```sh
clang --target=m68k-next-nextstep -mcpu=M68040 -c probe.s -o probe.o
ld64.lld -arch m68k -static -fvmlib -e _start -o probe probe.o
llvm-objdump --macho --private-header probe
```

The link warns that `-fvmlib` is obsolete and succeeds with file type
`EXECUTE`. It does not create a fixed-VM shared library. This precise emitter
gap is #215; its local reproduction is under the probe directory above.
Adding emission and qualifying a complete original shared-runtime/import
pair are distinct gates. This finding does not prove a faithful original
static-runtime closure is impossible; that smaller route remains under
investigation before choosing the larger shared-runtime rebuild.
