# Native DOS32 and DJGPP compatibility

[LLVM #45](https://github.com/ChickenParts/llvm/issues/45) requires both
cross-development and a compiler that runs on 386-class DOS with DPMI.
The release acceptance runs packaged `clang.exe` and `clang++.exe` in a DOS
guest, compiles and links C and C++ there, and executes the generated programs.
It also checks preprocessing, compile-only jobs, diagnostics, child exit
status, and repeated invocations. Measure CPU, memory, and DPMI requirements in
the actual guest. The first reference guest uses a 486.

| Tracking | Deliverable |
| --- | --- |
| [#331](https://github.com/ChickenParts/llvm/issues/331) | Explicit DJGPP target, GO32 COFF, archive and executable interoperability, and native linking |
| [#332](https://github.com/ChickenParts/llvm/issues/332) | DPMI, startup, runtime services, and C/C++ SDK |
| [#333](https://github.com/ChickenParts/llvm/issues/333) | Build, package, and execute Clang on DOS |
| [#334](https://github.com/ChickenParts/llvm/issues/334) | Reproducible packages, debugging, and end-to-end acceptance |
| [#347](https://github.com/ChickenParts/llvm/issues/347) | Native DOS32 cooperative threading and libc++ thread primitives |

Clang and LLD build the native DOS32 runtime from LLVM sources. The DOS-hosted
compiler will use that runtime. The explicit DJGPP target supports applications
that need the DJGPP SDK and GO32 ABI. Qualify MS-DOS with external CWSDPMI as
the first reference. [ChickenDOS #42](https://github.com/ChickenParts/ChickenDOS/issues/42)
tracks the external provider and native DPMI host work on that OS.

## Native DOS32 runtime checkpoint

Build the prototype with an existing native LLVM installation:

```sh
source_dir="$PWD/llvm/utils/dos32/native"
cmake -G Ninja -S "$source_dir" -B "$DOS32_BUILD/native" \
  -DCMAKE_TOOLCHAIN_FILE="$source_dir/ClangDOS32.cmake" \
  -DLLVM_TOOLS_DIR="$NATIVE_LLVM/bin"
ninja -C "$DOS32_BUILD/native" dos32_native
ruby "$source_dir/run.rb" "$DOS32_BUILD/native/NATIVE.EXE" \
  "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/native-guest"
```

LLD links a static i386 ELF payload inside an MZ executable. The loader
finds the executable through the DOS environment pathname and streams the
appended image from disk into DPMI extended memory. The image, BSS, heap and stack
share a 32-bit address space. The DOS write hook copies data through a 4 KB
conventional-memory transfer buffer and emits CRLF on the inherited stdout
handle.

The guest fixture uses LLVM libc's `puts` and compiler-rt's 64-bit
unsigned division. It checks initialized data, zero-initialized storage, and
the stack above 1 MB, writes a line longer than the transfer buffer, and
exits with status 37. The runner checks all stdout bytes, a clean exit with
status 125 without a DPMI provider, and status 126 for a truncated overlay.
The MZ prefix is under 7 KB, and the appended payload exceeds 1 MB. The
runner uses NASM for its independent serial reporter.

Startup passes the executable pathname as `argv[0]`, splits the PSP command
tail, and copies DOS environment strings into extended memory for `envp` and
`environ`. The runner checks empty and quoted command lines, including an
empty quoted argument and literal DOS path separators. The LLVM libc allocator
uses a 256 KB heap reserved in the DPMI image.

The guest also tests `calloc`, `realloc`, and `free`, then round-trips an
8,229-byte binary file through `open`, `write`, `lseek`, `read`, and
`close`. The runner checks the file bytes on the host. The file API uses
DOS handle positions, skips text conversion, and uses DOS 4.0 extended open
for creation and truncation. New files receive normal DOS attributes.

The main fixture also uses the runtime's synchronous DOS EXEC helper to run
the separately linked `CHILD.EXE`. The child checks its pathname, quoted
arguments and inherited environment, and the parent checks the exit status
and the error for a missing executable.

`setenv()`, `unsetenv()`, and `putenv()` update the process-local environment
visible through `getenv()` and `environ`. The pointer passed to `putenv()`
remains caller-owned. `dos32_spawn_wait()` passes the original DOS environment
to the child. `system()` returns `ENOTSUP` while the local environment differs
from that original environment.

`truncate()` resizes an existing regular file by path. `ftruncate()` resizes
an open writable regular file and preserves the file position shared by
duplicate descriptors. Extending a file fills the new range with zero bytes.
The requested length must fit in DOS's unsigned 32-bit file size.

The C runtime provides `stat`, `lstat`, and `fstat` for DOS files and
directories. The fixture checks file size and timestamps, missing paths,
invalid handles, and preservation of the open file position across `fstat`.
The metadata API uses FAT attributes and timestamps. DOS exposes no POSIX
owner or inode identity through these calls.

The standalone SDK generates `<sys/select.h>` from libc's public API spec and
provides the `fd_set` type and `FD_ZERO`, `FD_SET`, `FD_CLR`, and `FD_ISSET`
operations. `select` accepts descriptors below `nfds`, up to `FD_SETSIZE`.
Local disk files are ready for requested reads and writes, including reads at
EOF. Redirected standard handles that refer to local disk files have the same
behavior. Character devices use DOS IOCTL input/output status queries, which
do not consume pending input; bytes already buffered by libc are included in
the read result. The DOS null device is immediately readable at EOF and
writable.

Timeout waits poll against `CLOCK_MONOTONIC` and update the `timeval` with the
remaining interval. The DOS monotonic source advances at the BIOS timer rate
(about 55 ms), so expiration can be rounded up by one tick. A null timeout
waits until a requested handle becomes ready. DOS network redirected handles
and character drivers that reject the IOCTL status queries return `ENOTSUP`.
DOS has no exception-readiness interface, so a nonempty exception set also
returns `ENOTSUP`. Invalid descriptors return `EBADF`, invalid `nfds` or
timeouts return `EINVAL`, and failed calls leave the supplied descriptor sets
unchanged.

## Link a C program with Clang

Install the native runtime in Clang's resource directory using the standalone
Ninja project. Use a Clang build with the native DOS32 driver and its matching
LLD. The install step copies the startup object, MZ loader, linker script,
runtime archive, and headers generated from LLVM libc's public API
definitions. Header generation uses Python 3 and PyYAML.

Native `getpid()` returns the current DOS Program Segment Prefix as the
process ID. `access()` uses the permissions reported by DOS32 `stat()`.
The DOS read-only attribute governs `W_OK`. The execute bit is available
on directories for traversal, and regular files have no execute bit in
this permission model. `fchmod()` changes the read-only attribute of a
regular local file opened and tracked by the native SDK. Any write bit
requests writable mode. If DOS writes back a cached attribute on close,
the SDK reapplies the requested mode to the tracked path. A child EXEC
invalidates those paths. Further mode changes or a required close-time
reapply on an invalidated descriptor can report `ENOTSUP`.

The native signal API includes `sigaction()`, `sigprocmask()`, and the
signal-set helpers. Supported signals can be held pending while masked.
The threaded profile shares a per-thread mask with `pthread_sigmask()`.
`sigaction()` accepts zero flags or `SA_SIGINFO`.

Native DOS32 pipes serve as process-local byte streams for worker wakeups. DOS
EXEC leaves both endpoints in the parent process. Setting `FD_CLOEXEC` on an
ordinary DOS handle returns `ENOTSUP`.

`popen()` and `pclose()` use a uniquely created temporary spool file because
DOS EXEC has no inherited anonymous pipe. Read mode runs the command
synchronously inside `popen()` and returns the captured stdout stream. Write
mode buffers the caller's input and runs the command synchronously inside
`pclose()`. The default `r` and `w` modes preserve bytes; `rb`/`wb` are
equivalent, while `rt`/`wt` enable DOS text translation. These calls cannot
provide streaming or simultaneous bidirectional I/O; they use the current
`COMSPEC` and report the wait-style status returned by that command
interpreter. The runtime flushes stdio, serializes popen redirections, and
saves and restores the redirected standard descriptor before returning;
restoration failures return `-1`. Redirection is process-global, so callers
must serialize unrelated access to the redirected standard handle. Temporary
files are created under `TMP`, then `TEMP`, then the current directory, and
cleanup failures return `-1`. Since DOS `dup2()` requires an open target,
redirection to a closed standard descriptor fails with `EBADF` before changing
the descriptor table. Bidirectional modes such as `r+` are rejected with
`EINVAL`.

```sh
LLVM_TOOLS_DIR="$NATIVE_LLVM/bin"
resource_dir="$("$LLVM_TOOLS_DIR/clang" --print-resource-dir)"
cmake -G Ninja -S "$source_dir" -B "$DOS32_BUILD/native" \
  -DCMAKE_TOOLCHAIN_FILE="$source_dir/ClangDOS32.cmake" \
  -DLLVM_TOOLS_DIR="$LLVM_TOOLS_DIR" -DCMAKE_INSTALL_PREFIX="$resource_dir"
ninja -C "$DOS32_BUILD/native" install
"$LLVM_TOOLS_DIR/clang" --target=i386-pc-msdos hello.c -o HELLO.EXE
```

Explicit `-lc` and `-lm` use the SDK's linker-script aliases for `DOS32.A`.
These aliases are also included in the DOS-hosted compiler package.

The native SDK provides wide string and character APIs through `<wchar.h>`
and `<wctype.h>`. The bundled libc++ builds with wide characters enabled,
including `std::wstring` and `std::char_traits<wchar_t>`. Locale support is
limited to the C/POSIX locale. The installed `<limits.h>` supplies
`_POSIX_PATH_MAX`.

`<stdlib.h>` supplies the C `rand`, `srand` and `RAND_MAX` interface. The
process-wide generator uses LLVM libc's 32-bit xorshift recurrence with no
post-386 compare-exchange instruction. Seeding is deterministic, including
seed zero. The cooperative thread scheduler does not preempt either routine.
The `dos32_rand` Ninja target builds `RANDTEST.EXE` to check default seeding,
repeatability, distinct seeds and the result range. Compile the same
`rand_probe.c` with `clang++ --target=i386-pc-msdos -x c++` and the installed
SDK to exercise the `<cstdlib>` declarations and C++ linkage.

Native DOS32 defaults to i386 code and links an MZ with a DPMI payload in one
LLD job. The linker script addresses the payload from zero and places its bytes
after the conventional-memory loader on disk. The runtime subset currently
provides the C entry point, process data, allocation, basic output, and DOS
file handles. For regular files opened with `O_APPEND`, every nonempty
`write` seeks to the end of the file before transferring data. DOS performs
the seek and transfer as separate operations. Startup runs the ELF
initialization arrays and uses LLVM libc's exit handlers for teardown. Build
the C++ lifetime probe with
`--target=i386-pc-msdos -fno-exceptions` and run it under DPMI. It prints
`CTOR`, `MAIN`, `ATEXIT`, and `DTOR` in that order and exits with status 37.

Native `<sys/mman.h>` provides anonymous private `mmap`, `mprotect`, and
`munmap` on CWSDPMI hosts with page-attribute support. Programs that link
these functions reserve a separate 16 MB arena within the DPMI image. Override
this reserve at link time with, for example,
`-Wl,--defsym=__dos32_mmap_size=0x2000000` for 32 MB. The size must be a
positive multiple of 4096 bytes, below 2 GB, and fit within the DOS32 image
limit. Each 4096-byte arena page requires one byte of page-state metadata.
Programs that do not extract the mmap runtime member reserve neither the arena
nor its metadata, regardless of the override. The DOS host must provide
sufficient DPMI address space and memory for the requested mappings.
The SDK reports the DPMI page size through `sysconf(_SC_PAGESIZE)`.
Mappings support read/write access and inaccessible guard pages. Turning
an existing page into a guard requires all bytes on the page to be zero,
because DPMI uncommit discards contents. An unsupported protection or
mapping mode returns `ENOTSUP`. The `dos32_mmap` Ninja target and
`llvm/utils/dos32/native/run-mmap.rb` verify zero-fill, partial unmapping,
and both guard read and write faults on the pinned CWSDPMI r5 guest.

The default DOS32 image reserves 256 KB for the heap and 64 KB for the stack.
To change these reserves, link an object that defines absolute
`__dos32_heap_size` and `__dos32_stack_size` symbols in bytes. For example,
assemble and link this input alongside the program:

```asm
.globl __dos32_heap_size, __dos32_stack_size
.set __dos32_heap_size, 0xc0000
.set __dos32_stack_size, 0x40000
```

For a direct `ld.lld` invocation, place the corresponding `--defsym` options
before `-T dos32.ld`.

The install target also builds the upstream compiler-rt i386 builtins and
the static libc++, libc++abi, and libunwind libraries with Clang. The C headers
cover the implemented runtime entry points. This C++ profile is single-threaded
and disables wide-character and locale support, filesystem APIs, and the time
zone database. The C clock interprets the DOS wall clock as UTC.

```sh
"$LLVM_TOOLS_DIR/clang++" --target=i386-pc-msdos -c \
  "$source_dir/exception_main.cpp" -o "$DOS32_BUILD/main.o"
"$LLVM_TOOLS_DIR/clang++" --target=i386-pc-msdos -c \
  "$source_dir/exception_throw.cpp" -o "$DOS32_BUILD/throw.o"
"$LLVM_TOOLS_DIR/clang++" --target=i386-pc-msdos \
  "$DOS32_BUILD/main.o" "$DOS32_BUILD/throw.o" -o SDKTHROW.EXE
```

The guest probe allocates a `std::string`, throws from a second object file,
checks the intervening destructor, and returns status 37. The MZ payload
retains the static unwind tables and exception data.

## Native C++ RTTI guest checkpoint

The checked-in `rtti_main.cpp` and `rtti_objects.cpp` fixture exercises
polymorphic `typeid`, a downcast from the non-primary `Suffix` base,
cross-casts between unrelated bases in both directions, a failed pointer cast,
and a failed reference cast caught as `std::bad_cast`. Compile and link it with
the native `clang++` driver and LLD;
the driver selects the LLVM libc++, libc++abi, libunwind, DOS32 libc, and
compiler-rt archives. The fixture runs on the pinned MS-DOS 6.22 boot image
with CWSDPMI r5 at 486/128 MB, returns status 37, and writes exactly
`DOS32 RTTI PASS\r\n`. The serial marker is emitted by the independent DOSMARK
COM reporter.

Before running, verify the boot-image reference with ChickenDOS's
`tools/cdrom/check_refs.rb`. Then pass a fresh output directory:

```sh
ruby "$source_dir/run-rtti.rb" \
  --clangxx "$LLVM_TOOLS_DIR/clang++" --resource-dir "$resource_dir" \
  --boot-image "$MSDOS_BOOT_IMAGE" --cwsdpmi "$CWSDPMI_EXE" \
  --guest-runner "$MSDOS_GUEST_RUNNER" --out "$DOS32_BUILD/rtti"
```

The runner verifies SHA-256 pins for the boot image, CWSDPMI executable, and
ChickenDOS guest harness, then records tool, archive, fixture, image, and
result hashes in `rtti-acceptance.json`. The pinned guest harness hash is
`2abcd38d3af03c0f7c5e4d04376b355ed9755a6cf50a96c41cc5d7e14bd647e6`.

The secondary-base downcast regression is covered by
`clang/test/CodeGenCXX/dynamic-cast-exact-negative-offset.cpp`, which checks
the signed `i32 -4` adjustment on i386 and `i64 -8` on x86_64. The emitter now
constructs the negative `ptrdiff_t` constant with `ConstantInt::getSigned`.
This fixes the previous `APInt::isUIntN` assertion during IR generation.
`rtti_secondary_downcast.cpp` remains a small standalone compiler probe.

## Native DOS32 cooperative threads checkpoint

The opt-in runtime in `llvm/utils/dos32/native/threads` schedules up to seven
additional i386 tasks on separate 16 KB default stacks. Scheduling is
cooperative: tasks switch only at explicit yield and blocking synchronization
operations. DOS and DPMI calls remain synchronous and stall every task until
the call returns. Configure the native SDK with
`DOS32_ENABLE_COOPERATIVE_THREADS=ON` to install the scheduler and build the
DOS32 thread API in libc++ and the matching libc++abi with emulated TLS.
With the option off, the SDK builds the single-threaded libraries.

```sh
cmake -G Ninja -S llvm/utils/dos32/native -B "$DOS32_BUILD/native-sdk" \
  -DCMAKE_TOOLCHAIN_FILE="$PWD/llvm/utils/dos32/native/ClangDOS32.cmake" \
  -DLLVM_TOOLS_DIR="$LLVM_TOOLS_DIR" -DCMAKE_INSTALL_PREFIX="$DOS32_THREADED_RESOURCE" \
  -DDOS32_ENABLE_COOPERATIVE_THREADS=ON
ninja -C "$DOS32_BUILD/native-sdk" install
```

The libc++ guest checkpoint tests real `std::thread` create/join/detach,
`std::mutex`, condition-variable wait/notify, `std::call_once`, and
`std::notify_all_at_thread_exit`. It builds with Clang/LLD and Ninja, runs on
the pinned MS-DOS 6.22/CWSDPMI r5 guest at 486/128 MB, and verifies exactly
`DOS32 LIBCXX THREADS PASS\r\n`. The runner records the tool, SDK, fixture,
image, and guest result hashes.

The same opt-in archive provides compiler-emulated TLS when applications
compile with `-femulated-tls` and link `DOS32THREADS.A`. The
[TLS guest fixture](../utils/dos32/native/threads/README.md#compiler-tls-and-exit-acceptance)
verifies separate values on the main task and two workers, reverse TLS
destruction order, TLS access during destruction, and cleanup of the calling
task before global destructors on return from `main` and `std::exit`. An
exception-isolation lane uses a threaded libc++abi with emulated TLS and
overlaps active C++ exceptions on two workers. The suite also exercises
normal exit in a threadless executable.

Reproduce with the assertions-enabled Clang used for the guest fixture:

```sh
"$LLVM_TOOLS_DIR/clang++" --target=i386-pc-msdos \
  -resource-dir "$resource_dir" -march=i386 -std=c++17 -c \
  "$source_dir/rtti_secondary_downcast.cpp" \
  -o "$DOS32_BUILD/rtti-secondary-downcast.o"
```

## DOS-hosted compiler bring-up

The native target defines `__MSDOS__`. Its SDK supplies `<endian.h>`,
`<sys/types.h>`, and the implemented descriptor and working-directory
functions through `<fcntl.h>` and `<unistd.h>`. LLVM uses DOS drive-letter
and backslash rules for native paths.

An X86-only Clang and LLD cross-build configures with the DOS32 SDK and
Linux TableGen tools. The DOS CMake platform selects `clang.exe` and
`lld.exe` as executable names. Configure with `ClangDOSHost.cmake`, set
`LLVM_HOST_TRIPLE=i386-pc-msdos` and `LLVM_TARGETS_TO_BUILD=X86`, and use
`LLVM_NATIVE_TOOL_DIR` for TableGen. Set `LLVM_ENABLE_THREADS=OFF` and
`LLVM_INCLUDE_BENCHMARKS=OFF` for the threadless profile. Disable PIC,
plugins and the shared C API for LTO with `LLVM_ENABLE_PIC=OFF`,
`LLVM_ENABLE_PLUGINS=OFF` and `LLVM_TOOL_LTO_BUILD=OFF`. LLD still links
LLVM's static LTO libraries. Pass the resource directory from the
standalone DOS32 SDK's install step using `-resource-dir` in both C and C++
compiler flags. The hosted CMake configuration links its capability probes
against this SDK, including the 64-bit atomic operations in compiler-rt.
The DOS `Program` backend looks up
executables, passes arguments to synchronous EXEC, and reports the child
exit status. The 126-byte DOS command-tail limit triggers Clang's existing
response-file path for longer external jobs.

To build the cooperative profile, use the localized threaded libc++ and
the native DOS32 resource tree described above. Add these CMake options
to the hosted build and keep `-resource-dir` pointed at that tree:

```sh
-DLLVM_ENABLE_THREADS=ON -DLLVM_ENABLE_DOS_THREADS=ON \
-DLLVM_DOS32_THREADS_LIBRARY="$DOS32_THREADED_RESOURCE/lib/dos32/threaded/DOS32THREADS.A"
```

The configuration compiles C and C++ with `-femulated-tls` and checks that
the SDK can link real `std::thread`, condition-variable, and TLS code.
`LLVM_DOS32_THREADS_INCLUDE_DIR` can override the SDK include directory.
The hosted Clang and LLD configuration exercised in the guest uses
`LLVM_ENABLE_EH=OFF`. The standard LLVM thread pool is also tested separately
with two workers and distinct DOS task IDs.

The `host_program.cpp` guest fixture builds against the cross-build's
`Program.cpp.obj` and `StringRef.cpp.obj`. It verifies executable lookup,
quoted arguments, exit status, the command-tail boundary, and response-file
bytes. `host_process.cpp` checks the PSP process ID, environment, descriptor
repair, DPMI page size, and writable output buffers under MS-DOS. LLVM uses
page-aligned heap buffers for DOS32 linker output. `host_filesystem.cpp`
exercises 8.3 directory iteration, DOS TrueName, file identity across aliases
and reused descriptors, temporary-file cleanup, explicit exit recovery, and
libunwind backtraces. LLVM Support's crash cleanup is synchronous. See
[Native console control and signals](#native-console-control-and-signals)
for C signal delivery. The native SDK provides `qsort`, `localtime_r`,
`strftime`, and i386 `setjmp`/`longjmp`. The DOS32 wall clock, which has no
time-zone information, is treated as UTC. The DOS32 build omits Unix-domain
socket streams and builds the `std::wstring` conversion adapters only when the
host C++ library provides those types. The compiler's UTF-8, UTF-16, and UTF-32
conversions remain available.

The SDK builds libc++ streams with the C locale and narrow character support.
It provides string streams and ordinary `char` filename-based file streams.
Regular file streams currently pass bytes through, including CRLF pairs.
Standard output and error retain DOS LF-to-CRLF conversion.
Use `setmode` from `<io.h>` to select `O_BINARY` or `O_TEXT` for an open
descriptor. A successful call returns the prior mode. Binary mode passes
bytes through, including CRLF and Ctrl-Z. Text mode folds CRLF on input,
treats Ctrl-Z as end of input, and expands LF to CRLF on output. Flush any
buffered output before switching its descriptor mode.

The DOS-hosted `LLD.EXE` uses the ELF driver. On a headless 486 guest with
MS-DOS 6.22, CWSDPMI, and 128 MB of memory, it reported its version and
linked a fresh native MZ executable from an ELF object, the native SDK
loader and crt0, LLVM libc, and compiler-rt. The resulting executable
matched the Linux-hosted LLD output byte for byte and exited with status 37
in the DOS guest. The linker command used native 8.3 names and a response
file with `-m elf_i386 --oformat=binary --eh-frame-hdr --gc-sections` and
the SDK's `dos32.ld` as its link script.

Build the DOS tools and assemble the package from those binaries and the
installed DOS32 resource directory. The resource directory also needs the
Clang builtin headers in `include`.

```sh
ninja -C "$DOS32_HOST_BUILD" clang lld llvm-ar
ruby llvm/utils/dos32/host/package.rb \
  --clang "$DOS32_HOST_BUILD/bin/clang.exe" \
  --lld "$DOS32_HOST_BUILD/bin/lld.exe" \
  --llvm-ar "$DOS32_HOST_BUILD/bin/llvm-ar.exe" \
  --resource-dir "$DOS32_RESOURCE" --output "$DOS32_BUILD/package"
```

Copy the contents of the package to the root of the DOS `C:` drive. The
package includes `CLANGXX.EXE` for C++ driver mode and `LLVM-AR.EXE` for
creating and indexing archives. The VFS overlay retains logical header names,
including nested libc++ paths, while the physical files use 8.3 names. Load
CWSDPMI with `CWSDPMI -p` before running the tools.

The threaded package exposes its scheduler archive as
`C:\SDK\LIB\DOS32\THREADED\THREADS.A`. Pass that archive explicitly on C++
links using the threaded SDK. Compile sources with `-femulated-tls` to use
`thread_local` storage in the threaded profile.

```bat
CLANG.EXE -x c -resource-dir C:\SDK -ivfsoverlay C:\HDRS.OVL HELLO.C -o HELLO.EXE
CLANGXX.EXE -resource-dir C:\SDK -ivfsoverlay C:\HDRS.OVL HELLO.CPP -o HELLOXX.EXE
```

The SDK guest runner stages the package on a fresh FAT16 disk. It compiles
two C translation units, creates and indexes an archive, and links and runs
a C++ executable that calls both archived functions.

```sh
ruby llvm/utils/dos32/host/run-sdk.rb "$DOS32_BUILD/package" \
  "$DOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RB" "$DOS32_BUILD/sdk-guest"
```

The path runner builds and runs a C and a C++ program that use the packaged
signal API. The DOSLFN lane stages sources and writes executables under
long path components containing spaces. The plain lane uses 8.3 paths.
Both lanes use the packaged Clang and LLD and check the generated MZ
executables, stdout and DOS exit status. The path runner defaults to
512 MB of guest memory and accepts `DOS32_SDK_MEMORY_MB`.

```sh
ruby llvm/utils/dos32/host/run-sdk-paths.rb "$DOS32_BUILD/package" \
  "$DOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RB" "$DOS32_BUILD/paths-plain"
ruby llvm/utils/dos32/host/run-sdk-paths.rb --doslfn "$DOSLFN_COM" \
  "$DOS32_BUILD/package" "$DOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RB" \
  "$DOS32_BUILD/paths-lfn"
```

The threadless SDK from `d51733b0f7ba` passed the archive, plain-path and
DOSLFN path runs on MS-DOS 6.22 with CWSDPMI r5 at 486/512 MB. The DOSLFN
lane linked and ran `Native C fixture.exe` and `Native CXX fixture.exe` from
the long output directory. Both returned DOS status 37 and printed their
expected lines. The previous hosted compiler rejected the long source path.

Set `DOS32_SDK_MEMORY_MB=512` when running this acceptance test with the
larger threaded Clang and LLD binaries. On the pinned 486/MS-DOS 6.22 guest
with CWSDPMI r5, they compiled the C and C++ translation units, linked the
archive, and ran the resulting executable. It printed `archive-linked` and
returned status 37. The stock package passed the same check. The threaded
package also compiled and ran a C++ program that checks isolated `thread_local`
values on two `std::thread` workers and the main thread. Its compile command
uses a response file to fit the DOS command-line limit.

The hosted ThinLTO guest links three i386 bitcode translation units with
`--threads=2` and `--thinlto-jobs=2`, then checks `DOS32 THINLTO PASS` and
exit status 37. The same link with 16 KB worker stacks faulted in the libc
allocator. The DOS-hosted LLVM tool layout sets the default worker stack
size to 256 KB. Applications using the standard native layout retain a 16 KB
default and can request a specific size through `dos32_thread_create`.

```sh
ruby llvm/utils/dos32/host/threads/run-thinlto.rb "$DOS32_BUILD/package" \
  "$LLVM_TOOLS_DIR/clang" "$DOS_BOOT_IMAGE" "$CWSDPMI_EXE" \
  "$MSDOS_GUEST_RB" "$DOS32_BUILD/thinlto-guest"
```

The package was tested on a headless 486 guest with MS-DOS 6.22, CWSDPMI
r5, and 256 MB of memory. Clang preprocessed C and emitted an ELF object.
The packaged C and C++ drivers each invoked the DOS LLD and produced a
program that returned 37. The C program used `<stdio.h>` and wrote the
expected CRLF output. The C++ program used `<string>`, and a separate
Clang/LLD test caught a thrown value after stack unwinding ran a destructor.
Clang and LLD returned status 1 for malformed C and a missing input object,
respectively.

### Revision-pinned SDK handoff

The SDK built from LLVM revision `7efb4dfe0582` includes the mixed-separator
VFS fix and the IA-16 caller stack cleanup fix. Extract `dos32-sdk.tar.zst`
and copy the contents of `sdk/` to the root of the DOS drive. Use
`-resource-dir /path/to/resource` with the matching Linux cross tools.
`resource/` includes the DOS32 debug startup object. The accompanying
`MANIFEST.json` records each file's SHA-256, the cross-tool and runtime
identities, and the test results. Packaging the same inputs twice produced
identical SDK files.

The handoff passed on a headless 486 with MS-DOS 6.22 and CWSDPMI r5.

- DOS-hosted Clang compiled C, LLVM's archiver indexed the objects, and the
  packaged C++ driver and LLD linked a program that returned 37 in the guest.
- A response file using forward-slash SDK paths built all 15 unmodified zlib
  objects in one guest. The resulting `minigzip` recovered all 32,783 bytes
  in both the redirected and named-file round trips.
- The DOS-hosted compiler compiled the IA-16 stack-cleanup regression at
  `-march=8086 -Oz` in the small model. The object has an encodable
  `addw $8, %sp` after the call. Malformed C and a missing linker input
  each returned status 1.
- With the cross resources and GDB relay, the C++ fixture stopped at a
  source breakpoint, reported `local = 21`, unwound through `wrapper` to
  `main`, and returned 37 after detach.

### Building zlib in one MS-DOS guest

Stage zlib 1.3.1's unmodified top-level C sources and headers and its
`test/minigzip.c` in the SDK drive's root. Start CWSDPMI and use a fresh,
writable working directory with room for temporary files and build products.
The commands below use the SDK and sources on `C:` and the working directory
on `A:`.

Save the following as `FULL.RSP` in the working directory. Double the SDK path
backslashes in the Clang response file because its tokenizer consumes one
backslash as an escape. Forward-slash paths such as `C:/SDK` need no escaping.
At the DOS prompt, use single backslashes or forward slashes.

```text
-x c
-resource-dir C:\\SDK
-ivfsoverlay C:\\HDRS.OVL
-IC:/ -O2 -c
C:/ADLER32.C C:/CRC32.C C:/DEFLATE.C C:/INFBACK.C C:/INFFAST.C
C:/INFLATE.C C:/INFTREES.C C:/TREES.C C:/ZUTIL.C C:/COMPRESS.C
C:/UNCOMPR.C C:/GZCLOSE.C C:/GZLIB.C C:/GZREAD.C C:/GZWRITE.C
```

Save the archive member list as `C:\ZOBJECTS.RSP`. Also stage `C:\HEAP.O`,
an ELF32 object defining the absolute `__dos32_heap_size` symbol as `0x100000`
using the image sizing procedure above.

```text
ADLER32.O CRC32.O DEFLATE.O INFBACK.O INFFAST.O
INFLATE.O INFTREES.O TREES.O ZUTIL.O COMPRESS.O
UNCOMPR.O GZCLOSE.O GZLIB.O GZREAD.O GZWRITE.O
```

```bat
A:
SET TMP=A:\
SET TEMP=A:\
C:\CLANG.EXE @FULL.RSP
C:\LLVM-AR.EXE rcs ZLIB.A @C:\ZOBJECTS.RSP
C:\LLVM-AR.EXE t ZLIB.A
C:\CLANG.EXE -xc -resource-dir C:\SDK -ivfsoverlay C:\HDRS.OVL -IC:/ -O2 C:/MINIGZIP.C -x none ZLIB.A C:/HEAP.O -oMINIGZIP.EXE
```

To compile one file at a time, use this command for each source and object
pair from the lists above.

```bat
C:\CLANG.EXE -x c -resource-dir C:\SDK -ivfsoverlay C:\HDRS.OVL -IC:/ -O2 -fintegrated-cc1 -c C:/ADLER32.C -o ADLER32.O
```

Use a binary fixture containing CRLF, Ctrl-Z and NUL. Exercise both DOS
redirection and named files, and compare `OUTPUT.BIN` and `NAMED` with the
original input byte for byte. The named-file test uses a working copy
because `minigzip` replaces its input file on success.

```bat
MINIGZIP.EXE < C:\INPUT.BIN > DATA.GZ
MINIGZIP.EXE -d < DATA.GZ > OUTPUT.BIN
COPY /B C:\INPUT.BIN NAMED
MINIGZIP.EXE NAMED
MINIGZIP.EXE -d NAMED
```

On MS-DOS 6.22 with CWSDPMI r5, the full response-file build and the
single-file control produced byte-identical `ZLIB.A` and `MINIGZIP.EXE`.
The archive contained all 15 objects, and both round trips recovered the
complete 32,783-byte binary fixture.

### Source-level debugging in a DOS guest

The native SDK installs `dbgcrt.o`, a startup object that holds the
application after DPMI has set up its protected-mode segments. Use it in a
debug link in place of `crt0.o`. The debugger releases the hold and can then
set source breakpoints in the application.

Link an ELF image with the SDK's regular DOS32 script and use
`llvm-objcopy -O binary` to generate the executable. Keep the ELF file for
GDB. Both files then share exactly the same linked layout. This Ninja example
uses the in-tree C++ fixture. Set the three paths to your installed toolchain,
resource directory, and LLVM checkout.

```ninja
llvm_bin = /path/to/llvm/bin
sdk = /path/to/resource
llvm_src = /path/to/llvm-project
doslib = $sdk/lib/dos32

rule compile
  command = $llvm_bin/clang++ --target=i386-pc-msdos -resource-dir $sdk -g -O0 -fno-omit-frame-pointer -ffunction-sections -fdata-sections -c $in -o $out
rule link
  command = $llvm_bin/ld.lld -m elf_i386 --eh-frame-hdr --gc-sections -T $doslib/dos32.ld -o $out $in
rule mz
  command = $llvm_bin/llvm-objcopy -O binary $in $out

build check.o: compile $llvm_src/llvm/utils/dos32/host/debug-fixture.cpp
build check.elf: link $doslib/loader.o $doslib/dbgcrt.o check.o $doslib/DOS32.A $doslib/I386.A | $doslib/dos32.ld
build CHECK.EXE: mz check.elf
default CHECK.EXE
```

Start a headless QEMU DOS guest with local QMP and GDB sockets. Start CWSDPMI
and run `CHECK.EXE` in DOS. The application waits at the debug startup hold.
These QEMU options enable the two sockets.

```sh
-display none -qmp unix:/tmp/dos-qmp.sock,server=on,wait=off \
  -gdb unix:/tmp/dos-gdb.sock,server=on,wait=off
```

Once the QMP socket is available, attach from the host.

```sh
ruby /path/to/llvm-project/llvm/utils/dos32/host/run-debug.rb \
  /tmp/dos-qmp.sock /tmp/dos-gdb.sock /path/to/check.elf /path/to/llvm/bin/llvm-nm
```

```gdb
hbreak debug-fixture.cpp:5
continue
print local
backtrace
detach
```

The attach script reads the actual DPMI segment base from QEMU. It keeps the
application's offset registers and ELF symbols in the same address space,
translating memory and breakpoint requests to QEMU's linear addresses.
Keep debugger commands within the application segments. Detach before
returning to DOS or debugging another process.

On MS-DOS 6.22 with CWSDPMI r5, the fixture stopped at the return statement,
reported `local = 21`, and unwound through `wrapper` to `main`. The same
workflow stopped in unchanged zlib `minigzip` after its first input read,
reported `len = 16384`, and unwound to `main`.

The native DOS32 SDK declares `clock_gettime` in `<time.h>` and supports
`CLOCK_REALTIME` and `CLOCK_MONOTONIC`. Unsupported clock IDs return `-1` and
set `errno` to `EINVAL`. A failure to read either clock reports `EIO`.

The DOS32 `CLOCK_MONOTONIC` source reads the BIOS Data Area tick counter at
`0040:006C` and its pending midnight flag at `0040:0070` through a DPMI data
selector. It does not call INT 1Ah/AH=00, which would consume the flag DOS uses
to advance its date. The PIT-derived counter advances at about 18.2 Hz, so its
resolution is about 55 ms. This is suitable for elapsed-time deadlines and
profiling at DOS scale, not sub-tick measurements.

The BIOS provides only a one-bit midnight indication. Another DOS time service
can clear it before LLVM samples the counter, and sparse sampling across more
than one day cannot recover the number of elapsed wraps. When the counter moves
backward without a pending midnight flag, LLVM reanchors the counter and drops
that interval rather than treating an arbitrary reset as a full day. A DOS or
BIOS time adjustment that moves the counter forward is indistinguishable from
a long gap between samples. The clock therefore remains nondecreasing during
ordinary runs, but cannot promise accurate elapsed time across those resets or
long sampling gaps. `CLOCK_REALTIME` reads the DOS calendar and wall clock
and interprets them as UTC. DOS reports a hundredths-of-a-second field, which
the runtime converts to nanoseconds. The actual update rate depends on DOS
and the BIOS clock.

### Native console control and signals

The native `i386-pc-msdos` SDK provides the ISO C signal numbers, `signal`,
`raise`, and `abort`. DOS reflects Ctrl-C and Ctrl-Break through INT 23h; both
are delivered as `SIGINT`. The protected-mode interrupt stub only records a
pending signal. The C handler runs at the public `read` return boundary, after
the DOS transfer buffer has been copied, so it does not run inside the DOS
callback or while the shared transfer buffer is live. A pending signal raised
by another DOS call is delivered at the next completed `read`.

`SIG_DFL` terminates with a normal DOS termination type (0) and status
`128 + signum`; default Ctrl-C and Ctrl-Break therefore exit with status 130.
`SIG_IGN` lets the read continue. `abort` delivers `SIGABRT` to a registered
handler, then terminates with status 134 if that handler returns or is ignored.
Software `raise` supports `SIGABRT`, `SIGFPE`, `SIGILL`, `SIGINT`, `SIGSEGV`,
and `SIGTERM`. Hardware processor exceptions remain under the DOS/DPMI host's
control and are not converted into C signals. If the DPMI INT 23h setup cannot
lock its handler state or install the vector, software registration and
`raise` still work, but console control delivery is unavailable.

The pinned MS-DOS 6.22/CWSDPMI r5 guest runner checks plain input, caught and
ignored Ctrl-C and Ctrl-Break, default termination for each key, software
handler replacement/`raise`, default `raise`, and caught/ignored `abort`. Each
lane checks the exact DOS child status and launches a second child to prove
parent recovery. The C/DOS interrupt stub and pending-data pages are locked
with DPMI 0600h and unlocked when the process exits.

```sh
ruby llvm/utils/dos32/native/run-console-break.rb \
  "$CLANG" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/console-break"
```

Append a staged resource directory as the final argument when validating a
private SDK resource prefix.

### Native long filenames

The native file services use the DOS long-filename API when available.
The runtime uses 8.3 calls when a long-filename function reports that it
is unavailable. For metadata, it first resolves the long path to its short
alias when the host supplies name conversion without LFN attributes.
Ordinary file errors are returned directly. LLVM Support uses the same API
for path operations and closes the host's directory-search handle when the
iterator is exhausted or its last copy is destroyed.

The paired guest checks use MS-DOS 6.22 and CWSDPMI r5 with and without
DOSLFN 0.41f. A DJGPP-compatible client checks for the host API independently.
The native client tests the 8.3 alias in both guests, then checks long-name
open, create, append, truncate, stat, rename, canonicalization, and removal
in the LFN guest. It also runs a native child using its full long path.
Host-side FAT inspection verifies the exact names and bytes for two files
with the same short-name stem.
Use the driver from the
[DOSLFN 0.41f archive](https://www.ibiblio.org/pub/micro/pc-stuff/freedos/files/util/system/doslfn/0.41f/).
Its executable SHA-256 is
`bbc8347e95bdf5df6a9d226bd66a009fbc9003cce86b786b7c738e406f223251`.

```sh
ruby llvm/utils/dos32/native/run-lfn.rb \
  "$CLANG" "$LLD" "$DJGPP_ROOT" "$GO32_STUB" "$MSDOS_BOOT_IMAGE" \
  "$CWSDPMI_EXE" "$DOSLFN_COM" "$MSDOS_GUEST_RUNNER" "$DOS32_BUILD/lfn"
```

Pass `--host-filesystem-exe DOSFS.EXE` to also exercise DOS-hosted LLVM
Support path handling and directory iteration in both guests.
See [#357](https://github.com/ChickenParts/llvm/issues/357).

ChickenDOS `0a75b50a` implements `7160h` short-name conversion and `716Ch`
long-name open. It returns function unavailable for `7143h`. In that guest,
the probe reads and stats the same existing file by its long name and 8.3
alias. This exercises the alias fallback independently of the DOSLFN lane.
Native C signals and console-break handling are tracked in
[#356](https://github.com/ChickenParts/llvm/issues/356).

## Reference checkpoint

The DJGPP 2.05 SDK, GCC 12.2.0 and Binutils 2.30 produced an i386 GO32 executable.
On MS-DOS 6.22 with CWSDPMI r5, the C++17 reference probe verified the 32-bit
data model, arguments, environment, working directory, temporary-file I/O,
exception handling, and a synchronous child returning status 37. The guest
sets `TMP` and `TEMP` to the writable boot drive. The first run without them
failed at `tmpfile`. The harness passes with those settings and verifies that
the original boot image is unchanged.

```sh
ruby llvm/utils/dos32/reference/run.rb \
  "$DJGPP_CXX" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/reference"
```

Use a fresh output directory. The runner builds with Ninja, delegates
headless execution to ChickenDOS's `test/dos_tests/msdos_guest.rb`, and
records source, binary, compiler, boot image and provider hashes. The measured
MS-DOS boot image SHA-256 is
`439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0`.
The CWSDPMI r5 executable SHA-256 is
`d382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8`.

Baseline Clang at `167903f65bfa` emits ELF32 with
`--target=i586-pc-msdosdjgpp`, and its driver selects the IA16 MZ linker path.
The reference assembler rejects the ELF assembly directives. For #331, pin
and compare DJGPP's data layout, ABI and GO32 COFF structures before selecting
driver defaults. Verify mixed objects with the reference assembler/linker,
then qualify native object and executable production.

## GO32 object and C runtime checkpoint

Clang and llvm-mc accept the DJGPP spelling `i386-pc-msdosdjgpp`, with
`i586-pc-msdosdjgpp` also accepted. The C target selects GO32 COFF, i386
underscore names, the DJGPP scalar types and the DOS/GO32 predefined macros.
The driver defaults to the i386 CPU. The GO32 relocation field
includes its original symbol value. DISP32 also includes the negative
location within its source section. The MC regression checks the reference
assembler's bytes for both relocation forms and rejects a PE image-relative
relocation. Regular read-only data uses `.rodata`, which the DJGPP script loads
inside its text image. The earlier `.rdata` orphan was absent at runtime.

Use a reference DJGPP SDK installed under one prefix. The legacy driver path
delegates linking to the SDK's GNU driver. For an LLVM-only compiler and
linker workflow, select the LLD path below. The native `i386-pc-msdos` target
uses its own LLVM runtime and SDK.

```sh
"$CLANG" --target=i386-pc-msdosdjgpp --gcc-toolchain="$DJGPP_ROOT" \
  source.c -o program.exe
```

The first guest suite using the reference linker passed
the reference, both directions of mixed GCC/Clang C calls with relocated data,
and a Clang-built C `main` with arguments, environment, temporary-file I/O and
an `atexit` callback. Each executable uses the pinned DJGPP runtime and GNU
linker on MS-DOS 6.22 with CWSDPMI r5. A fifth guest lane verifies an exception
thrown by Clang C++ code, a destructor run during unwinding, and a typed
handler compiled by DJGPP GCC. The executable uses DJGPP's C++ and unwind
libraries. The driver lane builds and runs the C startup probe using one Clang
invocation and writes a GNU linker map.

## Native LLD DJGPP link checkpoint

LLD accepts the GNU emulation names `i386go32` and `go32` for native DJGPP
COFF linking. Select an SDK-provided GO32 MZ extender explicitly with
`--go32-stub`; LLD checks the stub's declared MZ length and copies its bytes
unchanged before writing the GO32 COFF body. This direct linker lane does not
invoke GNU ld or `stubify`:

```sh
"$LLD" -m i386go32 --go32-stub="$GO32_STUB" \
  -L"$DJGPP_ROOT/lib/gcc/i586-pc-msdosdjgpp/12.2.0" \
  -L"$DJGPP_ROOT/i586-pc-msdosdjgpp/lib" \
  "$DJGPP_ROOT/i586-pc-msdosdjgpp/lib/crt0.o" startup.o \
  -lgcc -lc -lgcc -o program.exe
```

The explicit driver selection uses the same pinned SDK but invokes LLD directly.
Pass an MZ stub supplied by the SDK licensee; LLD verifies its declared length,
copies it unchanged, and writes the GO32 COFF body after it. The stub is not
bundled with LLVM. For C, the driver selects `crt0.o`, `libgcc.a`, `libc.a` and
the second `libgcc.a` in the DJGPP order. For C++, it also selects
`libstdc++.a` and `libm.a`. `--ld-path` can name a private or installed LLD.
Without `-fuse-ld=lld`, the existing GNU SDK link path remains in effect.

```sh
"$CLANG" --target=i386-pc-msdosdjgpp --gcc-toolchain="$DJGPP_ROOT" \
  -fuse-ld=lld --ld-path="$LLD" \
  -Wl,--go32-stub="$GO32_STUB" source.c -o program.exe

"$CLANGXX" --target=i386-pc-msdosdjgpp --gcc-toolchain="$DJGPP_ROOT" \
  -fuse-ld=lld --ld-path="$LLD" \
  -Wl,--go32-stub="$GO32_STUB" source.cpp -o program.exe
```

The C link gate used the pinned SDK CRT and `libgcc`/`libc` archives. Its
GO32 v2.05 executable passed the startup, arguments, environment and
temporary-file probe under MS-DOS 6.22 with CWSDPMI r5. The driver regression
also checks explicit LLD selection, direct linker arguments, C++ runtime order,
the missing-stub diagnostic, `-nostdlib`, and that the default GNU route is
unchanged. The C++17 guest passed cross-object exception unwinding and cleanup.
Both directions of mixed C calls also passed when LLD linked Clang objects
with existing DJGPP reference objects.

```sh
ruby llvm/utils/dos32/reference/run.rb \
  --clang "$CLANG" --sdk-include "$DJGPP_INCLUDE" \
  --gcc-toolchain "$DJGPP_ROOT" \
  "$DJGPP_CXX" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/interop"
```

### Unmodified zlib applications

The zlib 1.3.1 guest check compiles the upstream `minigzip.c`, `example.c`, and
the library sources with Clang at `-O2`, with function and data sections and
DWARF 5 line tables. It creates a static GO32 archive with `llvm-ar` and links
both applications through the Clang driver and LLD. The runner stages pinned
DJGPP headers, CRT, and runtime archives. It verifies each executable's MZ stub,
linked DWARF, and archive extraction.

```sh
ruby llvm/utils/dos32/reference/run-zlib.rb \
  --tools "$LLVM_TOOLS_DIR" --sdk-root "$DJGPP_ROOT" \
  --go32-stub "$GO32_STUB" --boot-image "$MSDOS_BOOT_IMAGE" \
  --cwsdpmi "$CWSDPMI_EXE" --guest-runner "$MSDOS_GUEST_RUNNER" \
  --zlib "$ZLIB_1_3_1_TAR_XZ" --out "$DOS32_BUILD/go32-zlib"
```

On MS-DOS 6.22 with CWSDPMI r5, `minigzip` compresses and decompresses
65,537 bytes through redirected streams and named files. The host compares the
exact restored bytes and independently decompresses both guest-generated
streams. The guest rejects a gzip stream with a corrupted checksum and runs the
upstream compression and dictionary tests in `example.c`.

The same GO32 `minigzip` binary also ran on MS-DOS 5.00 with CWSDPMI r5.
Its redirected 65,537-byte round trip, independent host decompression, and
corrupt-checksum rejection passed. The GO32 C++ runtime binary completed
with the same serial sequence as on MS-DOS 6.22, including RTTI, the 64-bit
division helpers, and child-process exit and teardown. The MS-DOS 5.00 boot
image SHA-256 is
`e88c18df7329195f8b9cc0d99bbd28321110196ee933789c31e88fbaabdba9bd`.

### DOS32 application acceptance matrix

The SDK handoff through `c08ee6d82f41` was checked on a QEMU 486 with both
MS-DOS 5.00 and 6.22. Each DOS version ran the pinned DJGPP reference
executable, the Clang/LLD-built GO32 C++ runtime probe, and both GO32 and
native LLVM builds of unmodified zlib 1.3.1. All four workloads passed with
each of CWSDPMI r5 and HDPMI32 from [HX 2.22](https://github.com/Baron-von-Riedesel/HX/releases/tag/v2.22).
The application guests used 128 MB. Start the provider on the boot drive
with `CWSDPMI -p` or `HDPMI32 -r -a` before moving to the application
drive. The HDPMI32 executable SHA-256 is
`f343535102f92493b8d56f1baa47a014d026923768dcedc92d5692fc5d3c8683`.

Both zlib builds passed the upstream dictionary test. Each `minigzip`
restored all 65,537 bytes through named files and redirected streams, and
returned status 1 for the bad-checksum input. A host decoder independently
verified both guest-produced streams. The native build used the documented
1 MB heap override and zlib's `HAVE_UNISTD_H` configuration flag. The direct
DPMI probe also passed on both DOS versions with HDPMI32, including the
invalid-selector control, callback, interrupt and processor exception.

The packaged DOS-hosted compiler and linker passed the maintained C/C++
archive and link test on both DOS versions with CWSDPMI r5 at 512 MB.
Each guest-built program returned status 37 with exactly
`archive-linked\r\n` on standard output.

## GO32 runtime service slice

The maintained runtime fixture adds Clang-built heap, binary-file, process,
global constructor/destructor, RTTI, and C++ exception checks to the accepted GO32
link path. It stages only `crt0.o`, `libstdc++.a`, `libm.a`, `libgcc.a`, and
`libc.a` from the pinned DJGPP 2.05 / GCC 12.2 SDK. Clang links them through
LLD with `-nostdlib` and the explicit GO32 stub. The DJGPP profile selects the
SDK's C and C++ headers and uses the SDK's legacy `atexit` ABI. The fixture
source, linker map, tool hashes, and staged archive hashes are recorded in
`runtime-provenance.json`. These are user-supplied compatibility inputs. The
native LLVM DOS32 SDK package uses LLVM's runtime and ships separately from
the DJGPP SDK, CWSDPMI and the DOS boot image.

```sh
ruby llvm/utils/dos32/reference/run-runtime.rb \
  --clangxx "$CLANGXX" --lld "$LLD" --gcc-toolchain "$DJGPP_ROOT" \
  --go32-stub "$GO32_STUB" --boot-image "$MSDOS_BOOT_IMAGE" \
  --cwsdpmi "$CWSDPMI_EXE" --guest-runner "$MSDOS_GUEST_RUNNER" \
  --out "$DOS32_BUILD/runtime-332"
```

On the pinned MS-DOS 6.22 image with CWSDPMI r5, QEMU 486, and 128 MB, the
guest checked the parent arguments, 8-byte allocation alignment, 65,535- and
65,536-byte allocation boundaries, `realloc` preservation with an interleaved
allocation, and zero-filled `calloc` over 196,611 bytes. It also round-tripped
an 8-byte binary file containing NUL, Ctrl-Z, CR/LF, and high-bit bytes through
create, write, seek, read, `fstat`, `stat`, unlink, and a missing-path check.
The child process received a quoted `"two words"` argument, an inherited
environment variable, and returned status 37 through `spawnl(P_WAIT)`.

The C++ checks verify two dynamically initialized globals in both the parent
and the spawned child. The LLD map contains two adjacent constructor entries
from `runtime-ctors.o` and the pinned `libstdc++.a` member `eh_alloc.o`. The
archive member's 16-byte input alignment exposed the previous null-entry
fault. A separate Clang-built translation unit throws an `int`. The parent
catches that exact type and verifies a stack cleanup destructor ran. The
guest exercises `std::string`, multiple-inheritance RTTI cross-casts and
downcasts, and a rejecting reference cast caught as `std::bad_cast`. Another
check exercises the SDK's 64-bit unsigned division and remainder helpers on
i386.

The child emits its two global-destructor markers but never emits `DONE`. In the
parent, `MAIN_DONE` is followed by the `atexit` callback, both global
destructors, and only then the final `DONE` marker from the last destructor.
The runner checks this complete serial order and the two map entries.

The guest passed with no failure lines, QEMU exit status 0, and the boot image
unchanged.

The earlier November 26, 2026 guest run, before the RTTI and builtin checks
were added, records `RUNTIME.EXE` SHA-256
`b17214405d37102e2dfe96f27b216c7f3afc20df24ce6f3431fcd2cbdcd62ee0`,
`RUNTIME.MAP` SHA-256
`d8e2d3c1aa79bb1120a35f3ee683049a21468bd6fe11b065d7601622bdc79d41`, and
`result.json` SHA-256
`e4a7ed2d442786f643148560c48dfdb9b481a4673e68e220e7f2d00ca7ab1eca`. Its
serial markers, in order, are `DOS32REF_BEGIN`, `DOS32REF_THROW_OK`,
`DOS32REF_CHILD_DTOR_2`, `DOS32REF_CHILD_DTOR`, `DOS32REF_MAIN_DONE`,
`DOS32REF_ATEXIT`, `DOS32REF_PARENT_DTOR_2`, `DOS32REF_PARENT_DTOR_1`, and
`DOS32REF_DONE`. The result also records the pinned boot image hash
`439e68b58b0f9b227521da331ce094d4aba2d20854cf9801670f145703fad5a0` and
CWSDPMI r5 hash
`d382764a98cd86e604a817564283df62ac852b17f39eac76e2e34cd98352e5c8`.

### Direct DPMI services

The separate GO32 DPMI guest runs Clang- and LLD-built code on pinned MS-DOS
6.22 and CWSDPMI r5. It checks the provider's reported DPMI 0.90 version,
allocates and frees an LDT descriptor, and checks that freeing selector zero
is rejected. The diagnostic error value is recorded separately from the
required rejection.

The guest allocates a protected-mode memory block with DPMI function 0501h,
locks it with 0600h, and sets a separate selector's base and limit to access
the returned linear address. It checks reads and writes, unlocks with 0601h,
and frees the selector and block.
It also uses an allocated conventional DOS buffer for real-mode DOS file I/O
and checks its exact bytes. A real-mode callback is invoked via a temporary
software interrupt vector. The fixture restores the previous vector and frees
the callback before completing.

The guest also installs and reads back a protected-mode software interrupt
handler, invokes it once, and restores and verifies the previous vector. A
separate breakpoint generated by Clang's `__builtin_debugtrap` reaches an
installed DPMI processor-exception handler exactly once. The handler returns
through the host's 32-bit far-return frame, and the guest continues and
restores the original exception handler.

```sh
ruby llvm/utils/dos32/reference/run-dpmi.rb \
  --clang "$CLANG" --lld "$LLD" --sdk-root "$DJGPP_ROOT" \
  --go32-stub "$GO32_STUB" --boot-image "$MSDOS_BOOT_IMAGE" \
  --cwsdpmi "$CWSDPMI_EXE" --guest-runner "$MSDOS_GUEST_RUNNER" \
  --out "$DOS32_BUILD/dpmi-332"
```

The runner records pinned inputs, executable hashes, guest status, and the
semantic results in `dpmi-provenance.json`. This guest passed on a 486 with
128 MB and left the boot image unchanged. Additional DPMI providers are
tracked in [ChickenDOS #42](https://github.com/ChickenParts/ChickenDOS/issues/42).

## First DOS-hosted Clang acceptance

Use native TableGen binaries when cross-building Clang. The host harness below
currently tests the GO32 compatibility format. Adapt its target and object
checks when the native runtime can link `clang.exe`.

```sh
ruby llvm/utils/dos32/host/run.rb \
  "$DOS_CLANG" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" "$MSDOS_GUEST_RUNNER" \
  "$DOS32_BUILD/host-smoke"
```

The harness boots an untouched copy of the boot floppy and stages the compiler
as `C:\CLANG.EXE` on a private FAT16 disk. It runs the guest headlessly with
128 MB of RAM by default and verifies the DOS target reported by
`--version`, the expansion of a macro with `-E`, and an i386 COFF object
produced with `-c`. Use `--version-only` for the first launch and a fresh
output directory for each run. The guest's serial output, compiler version
and generated files remain in that directory.

Run this smoke test before staging the DOS-side SDK and qualifying in-guest C
and C++ linking and execution.

## DOS-hosted FAT12 boot-sector builder

`llvm-ia16-boot` can also be built as a DOS32-hosted executable with the
native DOS SDK. Include that executable in a normalized SDK package with
`--llvm-ia16-boot`; the package stages it as `IA16BOOT.EXE` and reports its
SHA-256. The option is optional so existing package commands keep their
current contents.

```sh
ninja -C "$DOS_LLVM_BUILD" llvm-ia16-boot
ruby llvm/utils/dos32/host/package.rb \
  --clang "$DOS_LLVM_BUILD/bin/clang.exe" \
  --lld "$DOS_LLVM_BUILD/bin/ld.lld.exe" \
  --llvm-ar "$DOS_LLVM_BUILD/bin/llvm-ar.exe" \
  --llvm-ia16-boot "$DOS_LLVM_BUILD/bin/llvm-ia16-boot.exe" \
  --resource-dir "$DOS32_RESOURCE_DIR" \
  --output "$DOS32_BUILD/ia16boot-sdk"
```

In the package, `IA16BOOT.EXE` finds `CLANG.EXE`, `LLD.EXE`, `SDK/`, and
`HDRS.OVL` beside itself. It uses response files for child invocations to fit
the DOS command-tail limit. The DOS default report replaces the output
extension with `.JSN` (`VBR.BIN` produces `VBR.JSN`); Linux keeps the existing
`.json` default. DOS output replacement preserves a previous regular file
while installing the new result, and rejects a directory at the output path.
`--version` prints the LLVM version for package and guest receipts.

The acceptance runner uses an unchanged copy of `examples/boot.c` and
`examples/fat12.json`, stages the package on a private FAT16 disk, and runs
`IA16BOOT.EXE` under MS-DOS 6.22 with CWSDPMI. It compares the exact 512-byte
sector and JSON report semantics with the matching Linux-hosted tool, checks
the BPB and `55 aa` signature, reruns over existing outputs, and verifies
compile/link failure propagation and preservation of an existing directory.
The runner records pinned guest and child-tool hashes in a host-side
`MANIFEST.json` receipt:

```sh
ruby llvm/utils/dos32/host/run-ia16-boot.rb \
  --host-tools "$LLVM_TOOLS_DIR" --sdk-manifest "$DOS_SDK_MANIFEST" \
  "$DOS32_BUILD/ia16boot-sdk" "$MSDOS_BOOT_IMAGE" "$CWSDPMI_EXE" \
  "$MSDOS_GUEST_RUNNER" "$DOS32_BUILD/ia16boot-acceptance"
```

## DOS-side reference linker checkpoint

The DOS executables from the [DJGPP mirrors](https://www.delorie.com/djgpp/getting.html)
passed a separate link-and-run check. Stage LD.EXE from the Binutils 2.30
`bnu230b.zip` and STUBIFY.EXE, CRT0.O, DJGPP.DJL, LIBC.A and LIBM.A from
DJGPP 2.05 `djdev205.zip`. Use GCC 12.2.0's LIBGCC.A and stage its libstdc++
archive as LIBCXX.A for the 8.3 filename. Set `FILES=64` in CONFIG.SYS. The
reference boot floppy's default file table caused GNU ld to fail with
`EMFILE` when opening inputs. Put CWSDPMI.EXE on the same writable drive
and set `TMP` and `TEMP` to that drive.

From the hard disk, run:

```bat
LD -o HOSTREF.EXE -T DJGPP.DJL CRT0.O STARTUP.O LIBGCC.A LIBC.A LIBGCC.A
STUBIFY HOSTREF.EXE
SET DOS32_TOKEN=BOOT
HOSTREF parent
```

STARTUP.O comes from `llvm/utils/dos32/interop/startup.c`. For the C++ lane,
replace STARTUP.O with `MAIN.O THROWER.O LIBCXX.A LIBM.A`. Build MAIN.O from
`llvm/utils/dos32/reference/host.cpp` with `-DDOS32_CXX_EXCEPTION` and
THROWER.O from `llvm/utils/dos32/interop/thrower.cpp`. Clang produced both C++
objects. The C startup and C++ unwind checks passed after linking inside
MS-DOS 6.22 with CWSDPMI r5. Compile those objects inside the guest when the
DOS-hosted Clang bootstrap is ready.

Native DOS32 `mktime` interprets calendar times as UTC, normalizes
calendar fields, returns seconds since the Unix epoch and sets `tm_isdst` to
zero. This UTC-only profile ignores `TZ`.
`difftime` computes differences without signed `time_t` overflow. The
`run-date-api.rb` probe checks these APIs with the normal Clang DOS32 driver
under both the pinned legacy and DOSLFN guest configurations.

Native DOS32 `fsync` and `fdatasync` commit regular file handles with DOS
INT 21h function 68h, including DOS directory and allocation metadata. Both
flush pending descriptor text translation first. Stdio buffering is managed
separately by `fflush`. DOS 3.3 or later is required. Pipes and character devices are
rejected with `EINVAL`, and invalid descriptors with `EBADF`. The
`run-fsync.rb` probe checks the native driver, file contents and metadata,
descriptor offsets, and error cases in the pinned DOS guests.
