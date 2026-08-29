# LLVM-libc for classic Macintosh M68k

The classic Macintosh target uses LLVM-libc as its standard C library. The
Macintosh API/ABI catalog remains responsible for Toolbox declarations and trap
bridges; LLVM-libc provides the language-level C interfaces built on top of
those declarations.

## Target configuration

The initial full-build target is:

```text
m68k-apple-classic
```

LLVM-libc recognizes `m68k` as a target architecture and `classic` as a target
operating system. Its platform configuration lives in:

```text
libc/config/classic/config.json
libc/config/classic/m68k/config.json
libc/config/classic/m68k/headers.txt
libc/config/classic/m68k/entrypoints.txt
```

The current profile is deliberately single-threaded, disables the strong stack
protector, and selects only routines which are either target-independent or
backed directly by the classic Memory Manager. Because a classic application
has one cooperative execution thread, `errno` uses LLVM-libc's shared-storage
mode rather than TLS or an external embedder hook. The profile does not imply
POSIX, Unix file descriptors, processes, signals, threads, locales, or a modern
operating-system kernel.

## Current library surface

The selected headers are:

```text
ctype.h
errno.h
limits.h
stdint.h
stdlib.h
string.h
```

The current entrypoint set contains:

- byte classification and case conversion;
- core memory and byte-string operations;
- integer absolute value and division;
- `bsearch` and `qsort`;
- `atoi`, `atol`, `atoll`, `strtol`, `strtoll`, `strtoul`, and `strtoull`;
- `malloc`, `calloc`, `realloc`, and `free`.

The integer conversion routines use the ordinary LLVM-libc parser and report
range failures through the process-wide `errno`. Floating conversion remains a
later slice, along with file and stream I/O, time, a small math profile, and the
interfaces needed by libc++.

## Allocation model

C allocations are nonrelocatable `Ptr` blocks in the current application heap:

```text
malloc       NewPtr
calloc       NewPtrClear
free         DisposePtr
realloc      GetPtrSize + NewPtr + copy + DisposePtr
```

`realloc` allocates the replacement before releasing the original block. A
failed growth therefore leaves the original allocation valid, as required by
the C contract. It deliberately does not use `SetPtrSize`, whose success would
have to be inferred through global Memory Manager error state.

Classic relocatable `Handle` blocks remain a separate Toolbox abstraction and
are never returned by the C allocator.

The Memory Manager bridge declarations are generated from the machine-readable
Mac68k API catalog; LLVM-libc does not carry a second copy of their trap words,
register assignments, or signatures.

## Building

Build Clang and LLD with the M68k backend, then configure a full LLVM-libc cross
build from the runtimes tree:

```sh
cmake -G Ninja -S llvm -B build \
  -DLLVM_ENABLE_PROJECTS='clang;lld' \
  -DLLVM_TARGETS_TO_BUILD='X86' \
  -DLLVM_EXPERIMENTAL_TARGETS_TO_BUILD='M68k' \
  -DCMAKE_BUILD_TYPE=Release
ninja -C build clang lld

cmake -G Ninja -S runtimes -B build-libc \
  -DLLVM_ENABLE_RUNTIMES=libc \
  -DLLVM_LIBC_FULL_BUILD=ON \
  -DLIBC_TARGET_TRIPLE=m68k-apple-classic \
  -DCMAKE_C_COMPILER="$PWD/build/bin/clang" \
  -DCMAKE_CXX_COMPILER="$PWD/build/bin/clang++" \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY

ninja -C build-libc libc
```

The target configuration adds the generated Macintosh compatibility SDK with
`-idirafter`, so LLVM-libc's own generated C headers take precedence while
`Memory.h` and the other Toolbox declarations remain available. The resulting
public headers and archive are ordinary LLVM runtime products and should
ultimately be installed together with the `mac68k-toolchain` component.

## Final-link discovery

`mac68k-link` discovers an installed LLVM-libc archive for ordinary final
links. The preferred installation path is:

```text
<clang-resource-dir>/mac68k/lib/libc.a
```

For compatibility layouts it also accepts `libc.a` directly in the runtime
directory or under `lib/m68k-apple-classic/`. A custom archive can be selected
with either:

```sh
MAC68K_LIBC=/path/to/libc.a clang --target=m68k-apple-classic ...
clang --target=m68k-apple-classic \
  -Wl,--mac68k-libc,/path/to/libc.a ...
```

The archive is placed after all explicit user objects and libraries, so its
members satisfy unresolved C-library references without disturbing normal
static-library ordering. If no archive has been installed, the linker preserves
the bootstrap behavior and completes the link without adding one.

`--mac68k-no-default-libc` disables environment and runtime-relative discovery.
It does not remove archives named explicitly in the ordinary linker input list.
An explicit `--mac68k-libc` archive and `--mac68k-no-default-libc` are mutually
exclusive. Both archive selection and discovery are final-link behavior and are
never added to relocatable `-r` links.

## Component boundary

The long-term split is:

| Component | Responsibility |
|---|---|
| LLVM M68k backend and Clang | code generation and ABI lowering |
| compiler-rt | compiler-generated integer and floating-point helper calls |
| LLVM-libc | standard C headers and functions |
| libc++abi and libc++ | C++ runtime and standard library |
| Mac68k API catalog | Toolbox types, constants, traps, callbacks, and docs |
| Mac68k target runtime | A5 setup, `CODE` relocation, startup, and teardown |
| Macintosh ROM/System Software | Memory Manager, QuickDraw, windows, events, files, and other Toolbox implementations |

The existing bootstrap helpers under `llvm/utils/mac68k` remain available until
the equivalent compiler-rt and LLVM-libc target archives are proven on System 6
and System 7.
