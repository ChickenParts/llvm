# LLVM-libc for classic Macintosh M68k

The classic Macintosh target uses LLVM-libc as its standard C library. The
Macintosh API/ABI catalog remains responsible for Toolbox declarations and trap
bridges; LLVM-libc provides the language-level C interfaces built on top of
those declarations.

## Target configuration

The full-build target is:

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

## Turnkey build and installation

`llvm-mac68k-libc` owns the complete build-to-resource-directory workflow. From
an llvm-project checkout containing an M68k-enabled Clang build:

```sh
llvm-mac68k-libc build \
  --source-root "$PWD" \
  --build-dir "$PWD/build-mac68k-libc" \
  --clang "$PWD/build/bin/clang" \
  --clangxx "$PWD/build/bin/clang++"

llvm-mac68k-libc verify --clang "$PWD/build/bin/clang"
```

The `build` command:

1. verifies that Clang can compile `m68k-apple-classic` code;
2. configures the `runtimes` tree for a full LLVM-libc cross build;
3. builds the upstream `install-libc` target;
4. installs the resulting `libc.a` and generated standard headers into the
   selected Clang resource directory;
5. writes `lib/libc.manifest.json` with deterministic byte counts and SHA-256
   checksums; and
6. verifies the complete staged installation before returning success.

By default the destination is:

```text
$(clang --print-resource-dir)/mac68k
```

`MAC68K_RUNTIME_DIR` or `--runtime-dir` selects another resource directory. The
`stage` subcommand accepts an already-built `install-libc` prefix, and `verify`
can audit an installation independently:

```sh
llvm-mac68k-libc stage \
  --install-prefix /path/to/install-libc \
  --runtime-dir /path/to/resource/mac68k

llvm-mac68k-libc verify \
  --runtime-dir /path/to/resource/mac68k \
  --json
```

Generated standard headers intentionally overlay the bootstrap headers in the
Mac68k include directory. Toolbox headers, generated manager headers, and other
files not owned by the LLVM-libc manifest are left intact.

The installed archive is:

```text
<clang-resource-dir>/mac68k/lib/libc.a
```

The source-tree command can be invoked as
`llvm/utils/mac68k/llvm-mac68k-libc`; installed toolchains expose
`llvm-mac68k-libc` in `bin`.

### Manual equivalent

The command above is equivalent to the following lower-level build:

```sh
cmake -G Ninja -S runtimes -B build-libc \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_ENABLE_RUNTIMES=libc \
  -DLLVM_LIBC_FULL_BUILD=ON \
  -DLIBC_TARGET_TRIPLE=m68k-apple-classic \
  -DCMAKE_C_COMPILER="$PWD/build/bin/clang" \
  -DCMAKE_CXX_COMPILER="$PWD/build/bin/clang++" \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
  -DLLVM_INCLUDE_TESTS=OFF \
  -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF \
  -DCMAKE_INSTALL_PREFIX="$PWD/build-libc/install"

cmake --build build-libc --target install-libc
llvm-mac68k-libc stage \
  --install-prefix "$PWD/build-libc/install" \
  --clang "$PWD/build/bin/clang"
```

The target configuration adds the generated Macintosh compatibility SDK with
`-idirafter`, so LLVM-libc's own generated C headers take precedence while
`Memory.h` and the other Toolbox declarations remain available.

## Final-link discovery

`mac68k-link` discovers the staged LLVM-libc archive for ordinary final links.
A custom archive can be selected with either:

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
