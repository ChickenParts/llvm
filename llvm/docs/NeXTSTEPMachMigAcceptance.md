# Original Mach MIG qualification (2026-10-17)

This #97 stage builds the archived NeXT MIG generator without modifying its
sources, shipped parser/scanner, original interface definitions or generated C.
The consumer kernel remains mk-108.1; guest execution uses the retained original
mk-108.28 kernel/disk. It does not establish a new kernel link or boot.

## Generator selection

The disk's installed `/usr/bin/mig` is a shell wrapper around
`/lib/${arch}/cpp` and `/usr/lib/migcom`. The CPP executable is absent. Shared
Clang therefore preprocesses the original `.defs` into immutable inputs for
MIG. The installed migcom executes all three streams successfully, but emits
`mach/...` includes incompatible with this archive's `sys/...` and `kern/...`
layout. Those 64 candidate C/header files are retained as failed evidence;
SDK header substitution and generated-source translation are not used.

The matching source is
`NeXTSrc/sgcmds-18/usr.bin/mig`. Its `#if NeXT` generator code emits the archive's
include paths. The external Ninja targets compile all 13 original C inputs,
including the shipped parser/scanner, at M68040/O0 and link against original
libl.a plus retained SDK crt0/libsys_s. Original libc-34.1 headers and mk-108.1
headers supply the matching API. The 160 MIG/libc inputs, 809 kernel inputs and
73 RELEASE files have identity checks. No yacc/lex regeneration is claimed for
the shipped MIG parser/scanner in this stage.

The MIG build explicitly defines `NeXT`, `NeXT_MOD`, `__GNU__` and the existing
BSD environment macro. The original cc-31.1 `gcc.c` supplied `__GNU__` itself.
This is essential: the original lexer selects ANSI `#type` stringification
under that macro, otherwise relying on traditional substitution inside quoted
strings. An initial build without it executes but emits literal `type` in
message descriptors; both kernel consumers reject those outputs. This is a
missing historical build predefine, not evidence of a new Clang miscompile.
The failed executable/outputs/logs are retained. No compiler flag was added.

## Maintained targets and original recipes

Use the selected RELEASE build described in
`NeXTSTEPMachReleaseCompileAcceptance.md`, adding:

```
-DNEXT_MIG_SOURCE_ROOT=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/sgcmds-18/usr.bin/mig
-DNEXT_MIG_LIBC_HEADERS=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libc-34.1/usr.include
-DNEXT_CONFIG_LEX_ARCHIVE=/home/blanham/projects/NeXT/references/original-source/NeXTSrc/libs-14.0.1/root/usr/lib/libl.a
```

```
ninja -C /mnt/build/llvm/next-kernel-release-20261017 \
  kernel-migcom-target kernel-mig-preprocess
```

`kernel-mig-preprocess` uses only original kernel/RELEASE includes, explicit
`-DNeXT -DKERNEL`, and `-DKERNEL_SERVER` for mach.defs, matching the original
kern/Makefile recipe. The original `kern` directory also supplies the unqualified
std_types.defs import used by kern_server_reply.defs. Header depfiles preserve
incremental preprocessing. It does not import a different SDK's definitions.

Execute the built `mig-tool/migcom.m68k` in an original guest with the three
preprocessed streams. Within separate `kern` and `kernserv` output directories,
the original recipes are:

```
migcom -i -server mach_server.c -header mach_interface.h < ../mach.i
migcom -server kern_server_server.c -header kern_server.h < ../kern_server.i
migcom -user kern_server_reply_user.c -header kern_server_reply.h < ../kern_server_reply.i
```

Run the original kern/Makefile egrep/sed recipe over mach_interface.h to produce
mach_user_internal.h. That derived header matches the archived header exactly.
Sync the owned guest before stopping, extract its outputs read-only, compare
all transferred input and executable bytes, and pin the output hashes.

`NEXT_KERNEL_MIG_DIR` selects a directory with the generated `kern/`, `kernserv/`
and receipt.json. `kernel-mig-identity` checks original definitions/Makefiles,
compiler, RELEASE receipt, all three current preprocessed streams, executed MIG
binary and all output hashes before the kernel C rules. It rejects changed
outputs, unsafe paths and changed file sets. Original archive headers retain
precedence; the generated root supplies missing includes. Generation still
requires explicit guest execution; no native ABI-unsafe generator is run.

## Qualified result and limits

The qualified output root contains `receipt.json`, `kern/*.c`, `kern/*.h`,
`kernserv/*.c` and `kernserv/*.h`. After recording guest output provenance,
reconfigure the existing RELEASE build to enable the verifier and include path:

```
cmake -G Ninja -S llvm/utils/nextstep/kernel \
  -B /mnt/build/llvm/next-kernel-release-20261017 \
  -DNEXT_KERNEL_MIG_DIR=/mnt/build/llvm/next-kernel-mig-20261017/gnu-generated
```

The following then passes:

```
ninja -C /mnt/build/llvm/next-kernel-release-20261017 \
  kernel/mach_user_internal.o kernel/kern_server_handler.o
```

Both original consumers compile without source/output edits, replacement
headers, new compatibility flags or diagnostic suppression. This clears their
missing-MIG include closures. The full selected build now compiles **241/250 C
and 1/3 assembly**, up from 239/250 C. All **242 emitted selected objects** verify
as MC68040 Mach-O relocatables. The aggregate correctly remains failing at
#184/#185/#187; ioconf still fails at #186. Other original MIG recipes, target
assym offsets, FPSP, additional link stages and final kernel link/boot remain
open. These two object builds do not establish RPC execution or IPC ABI runtime
acceptance.

The accepted generator executable has SHA256
`de07bbe3ab14107d07ccadeb22ab9ed0a7bd51ca086ff71cc45ba022963c23a2`.
The three guest invocations return zero. Read-only extraction confirms the
executed binary and all three transferred streams match host bytes, and the
renaming header matches the archive. The guest was synced and stopped after
each filesystem-writing run. QEMU, base disk, ROM, shared compiler and original
sources are unchanged. No LLVM rebuild was needed.

Evidence root: `/mnt/build/llvm/next-kernel-mig-20261017/`:

- `RESULT.json`, `gnu-generated/receipt.json`, `object-headers.log`;
- `migcom-gnu-build.log`, `gnu-consumer-build.log`, `aggregate-build.log`;
- `gnu-guest-output/`, `gnu-mig-launch.json`, `gnu-mig-console.log`;
- `final-negative-guards.log` rejects changed generated bytes and unsafe paths;
- the shared guest-run directory retains `gnu-mig-mach-status.png` and
  `gnu-mig-final-status.png` for the three zero exit statuses;
- `consumer-build.log` preserves installed-MIG include failures;
  `source-consumer-build.log` preserves the missing-__GNU__ descriptor failure.

Temporary raw extraction copies were removed after recording results; the
private guest overlay and extracted evidence remain. This stage consumes
original libc headers to build a generator; it does not change the broader
runtime/libc policy or claim a complete source-built OS.
