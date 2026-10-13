# Original consumer source rewrite audit

This audit records output-only changes that must not be used as a substitute
for compiler, assembler, SDK, linker, or runtime support. The `NeXTSrc` and
SDK trees remain read-only. Build-directory source inputs are required to be
byte-identical to their pinned originals; compiler preprocessing under the
archived Makefile flags remains part of the normal compiler invocation.

The supported CMake graph builds original utilities, exact-byte libdb staging,
the independent division/remainder fixture, and a source/toolchain receipt.
The configure-time C/header/generated-source/assembly adapters listed below
and their direct target modules have been removed. Setting
`NEXT_ENABLE_HISTORICAL_SOURCE_ADAPTERS` fails configuration. Declarative
recipe manifests, original Makefile generator invocations, source/input pins,
remain. The read-only generator-recipe target checks those records; the
generated-libc target fails closed because the exact original RPCGEN/MIG
executables are not pinned or provisioned. The old generated-output hash file
is retained as a historical adapter-output fingerprint only and is excluded
from source-faithful validation. These records do not prove that a removed
consumer target compiles.

## Confirmed rewrite paths

| Adapter | Introduction | Existing change | Source-faithful treatment |
| --- | --- | --- | --- |
| `prepare-libdb.rb` | `13d2692c8903` | Previously patched `internal.h` cast-lvalue macros; current checkpoint replaces this with exact-byte staging. | Keep identity staging and reject the removed `--patch` option. |
| `prepare-libc-static.rb` | `91c29e6f631a` | Edits 12 C units, including inline 68881 assembly, declarations, visibility, and public header declarations; creates ten SDK include aliases. | Copy pinned C sources byte-for-byte; remove generated SDK aliases. |
| `prepare-libc-ansi.rb` | `00ee8c9111fd` | Removes two original includes to avoid the unavailable `sys/time_stamp.h` path. | Keep includes and use only original SDK/source headers. |
| `prepare-libc-stdio.rb` | `ab09470b2e94` | Changes `exit` return type and replaces cast-lvalue reads/writes with pointer arithmetic. | Compile the original three units unchanged. |
| `prepare-libc-des.rb` | `75e8db1baa49` | Changes DES pointer/value parameters and changes `R.byte0` to `R.byte2`. | Compile the original DES source unchanged. |
| `prepare-libc-gen.rb` | `6a999fb7b112` | Changes source declarations/API behavior (including `qsort` and `random`) and emits SDK header aliases. | Stage source bytes unchanged; use no shadow headers. |
| `prepare-libc-generated.rb` | `faac66da3288` | Mutates MIG/RPC-generated C and emits target compatibility headers after running generators. | Preserve the original Makefile rules and source/output pins; generated libc targets stay unavailable until exact original RPCGEN/MIG executables are pinned and provisioned. |
| `prepare-libc-threads.rb` | `d67ce6607a9e` | Changes C inputs, translates `lock.s`, and rewrites AWK `continue` to `next`. | Keep C/assembly/AWK inputs exact; invoke the compiler with original preprocessing flags and report unsupported syntax. |
| `prepare-libc-mach-traps.rb` | `ee60df838071` | Translates preprocessed Motorola trap source into LLVM assembler syntax. | Feed the original `.s` input through the compiler's normal preprocessor and assembler. |
| `prepare-libc-next-sys-asm.rb` | `04edc10c6a1a` | Translates 127 assembly units and stages a syscall-header shim. | Remove the translator and shim; compile original units with the archived `ASSEMBLER` flags. |
| `prepare-libc-extra-asm.rb` | `8ba5291e9f13` | Translates extra assembly units and checks translated encodings. | Pass original units to the native assembler; syntax/encoding support belongs in LLVM. |
| `prepare-libc-csu-asm.rb` | `d64ae1557b1d` | Translates CSU assembly, including branch/directive spellings and `.stabs` handling. | Keep preprocessor input bytes and submit original source syntax to the assembler. |
| `prepare-objc.rb` | `f84c56ba6955` | Changes Objective-C runtime sources and headers (selector/range behavior, frozen selectors, class-reference mapping, type declarations, linkage, and assembly). | Stage all source/header inputs unchanged; preserve no behavioral compatibility edits. |
| `prepare-libm-sdk.rb` | `ae39b2d67f8d` | Rewrites 53 `__const__` function declarations in two SDK headers. | Use the original SDK headers byte-for-byte. |
| `prepare-shell.rb` | `9584df2cce26` | Edits shell C/header inputs and appends an overlay Git hash to the generated version string. | Use original consumer inputs and the archived version generator; remove the overlay hash. |
| `prepare-awk.rb` | `9757d592f37b` | Edits C and lexer inputs and patches generated lexer/parser outputs around host-tool differences. | Keep archived sources/grammar/token script unchanged; use only faithful recipe generation. |
| `prepare-libc-gmon-prof.rb` | `b33bc4d9987b` | Rewrites compiler-emitted `_mcount` assembly before assembling it. | Assemble compiler output directly; report unsupported symbol syntax. |

`translate-libc-csu-indr.rb` (`97d0c6e1b4a5`) ports the archived `indr -n`
object-generation operation. It changes Mach-O symbol records rather than
consumer source text; it remains outside the current supported target graph
and does not authorize rewriting source inputs.

## Reproduced compiler diagnostic

The fresh O0 Ninja build at
`/mnt/build/llvm/next98-consumer-source-identity-20261013/libdb-build` stages
all 14 libdb source/header inputs byte-for-byte. Building `next_libdb` without
the former forced `errno.h` include reports undeclared `errno` in `db.c`,
`dbLock.c`, `dbUnlink.c`, and `dbInit.c`, plus `assignment to cast is illegal,
lvalue casts are not supported` in `db.c` at the `_dbGetLen`/`_dbSetLen` sites.
The full compiler log is kept at
`/mnt/build/llvm/next98-consumer-source-identity-20261013/libdb-ninja-no-forced-errno.log`.
These are visible source/SDK/compiler limitations, not repaired staged code.

## Scope limits

This inventory is not evidence that every listed source group was rebuilt
after removal. Each identity-stage test and target build must record its own
result. A failed compile on original bytes is the required honest outcome
until the underlying LLVM or SDK support exists.
