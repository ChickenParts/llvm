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
  up to seven additional tasks, with a 256 KB default stack per task.
- Worker stacks are allocated from the DOS32 heap. The stock DOS32 link script
  reserves 256 KB, which is not enough for the default worker stack plus the
  runtime's task-local allocations. Applications that create workers with a
  zero stack-size argument must reserve a larger heap with
  `__dos32_heap_size`.
- Each task has its own stack and saved i386 callee-saved registers. The
  context switch does not save x87 or SIMD state.
- `dos32_thread_get_specific` and `dos32_thread_set_specific` access one
  pointer in the task control block. TSS keys provide a separate 16-slot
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
- Cancellation and POSIX `pthread` symbols are unsupported.

The runtime archive is installed only when the standalone native runtime is
configured with `DOS32_ENABLE_COOPERATIVE_THREADS=ON`. libc++ selects the DOS32
thread API only with `LIBCXX_HAS_DOS32_THREAD_API=ON` and
`LIBCXX_ENABLE_THREADS=ON`. The public native driver does not select this
profile automatically; consumers must link `DOS32THREADS.A` explicitly.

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
It also raises the private link-script heap reservation to 1 MB for these
multi-worker fixtures; the SDK resource remains unchanged.

```sh
ruby llvm/utils/dos32/native/threads/emutls/run.rb \
  --clang "$LLVM_TOOLS_DIR/clang" --resource-dir "$DOS32_THREADED_RESOURCE" \
  --boot-image "$MSDOS_BOOT_IMAGE" --cwsdpmi "$CWSDPMI_EXE" \
  --guest-runner "$MSDOS_GUEST_RUNNER" --out "$DOS32_BUILD/emutls-acceptance"
```
