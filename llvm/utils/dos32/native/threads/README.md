# Experimental DOS32 cooperative threading

This directory provides an opt-in cooperative threading runtime for LLVM's
native `i386-pc-msdos` target. Its C ABI has separate stacks, create/join/
detach/yield, per-task user data and TSS keys with destructors, mutexes,
condition variables, and sleeping. An opt-in libc++ platform API connects that
runtime to `std::thread`, mutexes, condition variables, and `std::call_once`.
The default DOS32 runtime and single-threaded SDK profile are unchanged.

## Scheduling and DOS calls

The scheduler is round-robin and cooperative. It switches only when a task
calls `dos32_thread_yield`, blocks in `dos32_thread_join` or
`dos32_condition_wait`, or contends in `dos32_mutex_lock`. It has no timer
interrupt handler and does not preempt ordinary code. A task that never yields
or blocks can prevent other tasks from running.

DPMI 1.0 allows some hosts to preempt between virtual machines, but defines no
multitasking among DPMI clients in one virtual machine. This runtime therefore
owns its task switching and does not depend on a CWSDPMI-specific thread
extension. See the [DPMI 1.0 specification, section
"DPMI Multitasking Support"](https://docs.pcjs.org/specs/dpmi/1991_03_12-DPMI_Spec_v10.pdf).

The DOS32 libc currently performs DOS work synchronously through DPMI's
simulated real-mode interrupt service. A task remains the only running task
for the duration of any DOS or DPMI call. Other tasks make no progress while
that call is in progress; the scheduler resumes them after it returns. This
avoids entering DOS concurrently and keeps the shared transfer buffer, DOS
handle bookkeeping, and real-mode register frame single-owner. No DOS call
implicitly yields.

## Internal ABI and limits

- The main task is created implicitly with a nonzero id. The runtime supports
  up to seven additional tasks, with a 16 KB default stack per task. Hosted
  DOS tools can set the weak absolute symbol `__dos32_thread_stack_size` to
  reserve a larger default without changing ordinary DOS32 applications.
- Worker stacks are allocated from the DOS32 heap. Applications that request
  larger stacks must reserve enough heap for them and the runtime's other
  allocations.
- Each task has its own stack and saved i386 callee-saved registers. The
  context switch does not save x87 or SIMD state.
- `dos32_thread_get_specific` and `dos32_thread_set_specific` access one
  pointer in the task control block. TSS keys provide a separate 128-slot
  per-task value table. The runtime invokes key destructors at task exit for
  up to four passes, allowing destructors to repopulate a key.
- Mutex acquisition yields while another task owns the lock. Condition waits
  release the supplied mutex, sleep until signaled, and reacquire it before
  returning. Callers must use a predicate loop. Signal and broadcast make
  waiters runnable without preempting the signaling task.
- libc++ uses the DOS32 TSS API to run its thread-specific cleanup and supports
  `std::notify_all_at_thread_exit`. The C++ guest fixture checks that this
  cleanup runs before a joined worker becomes finished.
- The opt-in archive includes an `-femulated-tls` provider for compiler TLS.
  It keeps a separate emutls object table and C++ TLS destructor list in each
  task's TSS. Object destructors run in reverse registration order while that
  task's TLS storage is still available; storage is reclaimed after the list
  drains. The DOS32 libc exit hook cleans the exiting task before global C++
  destructors. A worker that calls `std::exit` therefore cleans its own TLS
  and does not run the suspended main task's TLS destructors.
- Emutls control indices are shared between tasks. This provider relies on the
  scheduler's cooperative execution: no task switch occurs during index
  assignment or allocation. Do not use it with preemptive scheduling.
- The opt-in C `<pthread.h>` facade exposes a bounded subset over this
  cooperative scheduler. It supports create/join/detach, caller-provided
  stacks, mutexes, condition variables, timed waits using realtime or
  monotonic clocks, rwlocks, once, TSS destructors, deferred cancellation,
  cleanup handlers, and per-task `errno`. Process-shared synchronization
  attributes return `ENOTSUP`.
- `PTHREAD_STACK_MIN` is 16 KB. Supplied stacks remain owned by the caller and
  must stay valid until the thread has been joined or has finished after
  detachment. The runtime supports at most seven non-main threads at a time.
- Asynchronous cancellation returns `ENOTSUP`. Deferred cancellation is
  delivered at `pthread_testcancel`, condition waits, joins, and the native
  I/O poll hook. Condition-wait cancellation reacquires the mutex before
  running cleanup handlers.
- `pthread_kill` supports signal zero and `SIGVTALRM`. Native `poll`, `select`,
  and process-local pipe wait paths check for queued signals at cooperative
  checkpoints. A dispatched signal interrupts the wait with `EINTR`. Arbitrary
  code and synchronous DOS/DPMI calls run without signal interruption.
  `pthread_sigmask` manages `SIGVTALRM` only and returns `ENOTSUP` for other
  signal numbers.

When `DOS32_ENABLE_COOPERATIVE_THREADS=ON`, the standalone native SDK also
installs the opt-in public `<pthread.h>`, its DOS-specific ABI headers, and a
`libpthread.a` linker alias alongside the existing `DOS32THREADS.A` archive.
Consumers that need POSIX thread symbols use `-lpthread`; the default
single-thread SDK does not install the pthread header or alias.

`pthread/run.rb` builds and links the public C API fixture through the
installed header and `-lpthread`, then runs it on the pinned MS-DOS 6.22 and
CWSDPMI r5 guest. It checks lifecycle, synchronization, timed waits, rwlocks,
once, TSS destructor passes, deferred cancellation and cleanup, custom stacks,
`errno` isolation, masked `SIGVTALRM` delivery, signal interruption of a
blocked `poll`, and a self-pipe write waking `poll` and `select`. The fixture
exits with status 37 and writes `DOS32 PTHREAD PASS`.

## CRuby on DOS32

Stock CRuby 4.0.10 builds and runs on 486 MS-DOS 6.22 with CWSDPMI r5 and
DOSLFN. The qualified profile includes pthread-backed threads, queues, fibers,
GC, regular and positioned file I/O, `Date`, `StringIO`, `JSON`, RubyGems
loading, and synchronous `IO.popen` output capture. Use the staged threaded SDK
and its matching Clang resource headers. The SDK provides `pthread_getattr_np`,
`pthread_attr_getstack`, and `pthread_attr_getguardsize` so Ruby can find the
actual stack bounds.
[Threaded SDK build](../../../../docs/DOS32Parity.md#native-dos32-cooperative-threads-checkpoint)

From a separate Ruby build directory, configure the original sources with the
Linux-host Clang and LLD binaries and the threaded resource directory:

```sh
clang_resource=$("$LLVM_TOOLS_DIR/clang" -print-resource-dir)
mkdir -p "$DOS32_THREADED_RESOURCE/include"
cp -R "$clang_resource/include/." "$DOS32_THREADED_RESOURCE/include/"
target="--target=i386-pc-msdos -march=i486 -femulated-tls -resource-dir $DOS32_THREADED_RESOURCE"
env CC="$LLVM_TOOLS_DIR/clang $target" CXX="$LLVM_TOOLS_DIR/clang++ $target" \
  AR="$LLVM_TOOLS_DIR/llvm-ar" NM="$LLVM_TOOLS_DIR/llvm-nm" \
  LD="$LLVM_TOOLS_DIR/ld.lld" RANLIB="$LLVM_TOOLS_DIR/llvm-ar s" \
  CPPFLAGS=-DGC_CAN_COMPILE_COMPACTION=0 \
  LDFLAGS='-Wl,--defsym,__dos32_heap_size=0x1800000 -Wl,--defsym,__dos32_stack_size=0x80000 -Wl,--defsym,__dos32_mmap_size=0x2000000' \
  PKG_CONFIG_LIBDIR=/nonexistent ac_cv_c_bigendian=no \
  "$RUBY_SOURCE/configure" --host=i386-pc-msdos --build=x86_64-pc-linux-gnu \
  --prefix=/ruby --with-baseruby="$HOST_RUBY" --with-thread=pthread \
  --disable-install-doc --disable-yjit --disable-zjit --without-gmp \
  --disable-shared --with-static-linked-ext \
  --with-ext=cgi/escape,coverage,date,digest,fcntl,io/nonblock,io/wait,json,json/parser,json/generator,monitor,objspace,ripper,stringio,strscan
```

Run the original extension configuration, build, and install targets from Ninja:

```ninja
rule install_ruby
  command = gmake -j6 configure-ext && gmake -j6 main && gmake -j6 install-nodoc DESTDIR="$$PWD/stage" && touch $out
build installed.stamp: install_ruby Makefile
build install: phony installed.stamp
default install
```

After `ninja install`, copy `stage/ruby` to `/ruby` on the guest drive. Run
`\RUBY\BIN\RUBY.EXE SCRIPT.RB` with DOSLFN and CWSDPMI loaded.
The extension list includes the parent `json` directory so the stock extension
configuration visits and statically links its parser and generator.
Stock CRuby uses current-drive paths such as `/ruby/lib/ruby/4.0.0`. The
ChickenParts DOS port also supports drive-relative paths, both directory
separators, semicolon-separated `PATH` and `RUBYLIB`, and DOS `NUL` as
`IO::NULL`. [Source branch](https://github.com/ChickenParts/ruby/tree/metachicken)
The 32 MB mmap reserve provides space for the heap pages RubyGems allocates
when explicitly loaded with `require 'rubygems'`. The profile disables optional
GC compaction because its protection-fault recovery needs facilities beyond
the DOS32 mmap implementation.
`IO.popen` reports the `COMSPEC` interpreter's status, which DOS 6.22 may return
as zero even when the external command exits nonzero.

### Offline RubyGems profile

Build zlib 1.3.1, libyaml 0.2.5, and OpenSSL 3.5.9 from release sources using
the same native target and SDK. Append `,zlib,psych,openssl` to Ruby's
`--with-ext` list and supply the installed prefixes with `--with-zlib-dir`,
`--with-libyaml-dir`, and `--with-openssl-dir`. The SDK needs `clearerr`,
`gettimeofday`, `nanosleep`, drive-aware `realpath`, and support for
stat-derived modes in `chmod` and `fchmod`.

For OpenSSL, select its generic `gcc` Configure profile with `CC`, `CXX`,
`AR`, and `RANLIB` set to the native-target LLVM tools. Use these options
with `--prefix` and `--libdir=lib`, then invoke `build_libs` and `install_dev`
from the generated build through Ninja.

```text
--with-rand-seed=none -UMSDOS -DNO_SYSLOG -DRIO_POLL_METHOD=3
no-apps no-asm no-async no-docs no-dso no-module no-posix-io
no-shared no-sock no-threads no-ui-console
```

This profile disables network sockets, the console UI, and automatic RNG
seeding. Use it for offline digest and package operations. Regenerate
extension Makefiles when switching SDKs or dependency prefixes. If an
incremental build retains the previous resource directory, move the generated
`ext` directory aside and rerun `configure-ext`.

The DOS 6.22 guest verified a Psych round trip and an OpenSSL SHA-256 test
vector. RubyGems built a local gem, installed it under `/GEMS`, activated it by
name, and loaded its library.

## Building the threaded SDK

The standalone native SDK configuration `DOS32_ENABLE_COOPERATIVE_THREADS=ON`
builds threaded libc++ and libc++abi and installs the runtime archive. In a
standalone libc++ build, `LIBCXX_HAS_DOS32_THREAD_API=ON` and
`LIBCXX_ENABLE_THREADS=ON` select the same libc++ API. Consumers link
`DOS32THREADS.A` explicitly. In the 8.3 DOS SDK package, the archive is
`C:\SDK\LIB\DOS32\THREADED\THREADS.A`.

## Guest acceptance fixture

`run.rb` builds the C runtime archive and fixture with Clang, LLD, `llvm-ar`,
and Ninja, then runs it on the pinned MS-DOS 6.22 and CWSDPMI r5 guest. The C
fixture checks lock contention, condition-variable signal and broadcast,
separate stacks, task-specific data and TSS destructor callbacks, return
values, stale handles, and repeated create/join reuse. It exits with status 37
and writes `DOS32 THREADS PASS`.

The runner accepts explicit paths so it can use the existing staged SDK and
guest handoff without reconfiguring the shared build:

```sh
ruby llvm/utils/dos32/native/threads/run.rb \
  --clang "$LLVM_TOOLS_DIR/clang" --resource-dir "$DOS32_BASE_RESOURCE" \
  --boot-image "$MSDOS_BOOT_IMAGE" --cwsdpmi "$CWSDPMI_EXE" \
  --guest-runner "$MSDOS_GUEST_RUNNER" --out "$DOS32_BUILD/runtime-substrate"
```

`libcxx/run.rb` builds the libc++ guest fixture and runtime archive, compiles
the same fixture with exceptions disabled as a header smoke check, and runs
the executable on the same pinned guest. The libc++ build must be configured
with `LIBCXX_ENABLE_THREADS=ON`, `LIBCXX_HAS_DOS32_THREAD_API=ON`, and
`LIBCXX_CXX_ABI=system-libcxxabi`. The fixture covers `std::thread` create,
join and detach, distinct thread IDs/stacks, contended `std::mutex`, condition
variable notify/wait, `std::call_once`, and `std::notify_all_at_thread_exit`.

For a threaded SDK used to build LLVM tools, also enable
`LIBCXX_ENABLE_LOCALIZATION` and `LIBCXX_USE_COMPILER_RT`. The localized
profile ran a `std::thread` worker that formatted and checked a string through
`std::ostringstream` on the pinned DOS guest. This qualification uses the
staged single-threaded libc++abi. Interleaved C++ exceptions across tasks
still require a threaded libc++abi and guest qualification.

```sh
ruby llvm/utils/dos32/native/threads/libcxx/run.rb \
  --clang "$LLVM_TOOLS_DIR/clang" --resource-dir "$DOS32_BASE_RESOURCE" \
  --libcxx-build "$DOS32_THREADED_LIBCXX_BUILD" \
  --boot-image "$MSDOS_BOOT_IMAGE" --cwsdpmi "$CWSDPMI_EXE" \
  --guest-runner "$MSDOS_GUEST_RUNNER" --out "$DOS32_BUILD/libcxx-thread-acceptance"
```

The runner stages a private overlay under the selected output directory at
`staged-sdk/lib/dos32`. The public include root is `include`, and the archive
is `threaded/DOS32THREADS.A`.

## Compiler TLS and exit acceptance

`emutls/run.rb` builds the opt-in archive from the scheduler, context switch,
and emutls provider. It adds the DOS-only weak cleanup hook to a private copy
of `libdos32_runtime.a`; the input resource tree remains unchanged. The runner
uses `-femulated-tls`, explicit LLD selection, and the matching threaded
libc++abi profile. It checks archive extraction in the linker maps and records
all source, tool, SDK, executable, and guest-result hashes.

The pinned DOS guests verify main TLS initialization from an early global
constructor, two isolated workers and the main task, reverse TLS destructor
order, TLS access from destructors, and cleanup before later global
destructors. Separate invocations exercise normal return, `std::exit`, and
`std::exit` called by a worker; the worker-exit fixture also confirms that the
suspended main task's TLS destructors do not run. A no-scheduler program
checks that the weak hook leaves the default exit path usable. The threaded
libc++abi lane overlaps two active typed exceptions and checks each worker's
`std::current_exception` result.

The exception-isolation lane requires a libc++abi built with
`LIBCXXABI_ENABLE_THREADS=ON` and `-femulated-tls`, plus the matching localized
threaded libc++ and libunwind archives. The runner checks the ABI's TLS-global
symbols and the actual guest behavior instead of requiring fixed hashes for
those rebuildable archives. It pins the DOS32 runtime archive member layout,
boot image, CWSDPMI, and ChickenDOS guest runner. The private resource overlay
stages the current public thread API header and verifies it against the source.

```sh
ruby llvm/utils/dos32/native/threads/emutls/run.rb \
  --clang "$LLVM_TOOLS_DIR/clang" --resource-dir "$DOS32_THREADED_RESOURCE" \
  --boot-image "$MSDOS_BOOT_IMAGE" --cwsdpmi "$CWSDPMI_EXE" \
  --guest-runner "$MSDOS_GUEST_RUNNER" --out "$DOS32_BUILD/emutls-acceptance"
```

`pthread_getattr_np` reports each task's actual stack allocation. For the main
task, the stack extends from the linker-defined heap limit to the loader stack
top; worker ranges use the scheduler's allocated or caller-supplied bounds.
`pthread_attr_getstack` retrieves that range, and
`pthread_attr_getguardsize` reports zero because these stacks do not have a
guard page. A joined or otherwise released task ID returns `ESRCH`.
