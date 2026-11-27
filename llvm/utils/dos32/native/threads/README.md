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
  up to seven additional tasks, with a 16 KB default stack per task.
- Each task has its own stack and saved i386 callee-saved registers. The
  context switch does not save x87 or SIMD state.
- `dos32_thread_get_specific` and `dos32_thread_set_specific` access one
  pointer in the task control block. TSS keys provide a separate 16-slot
  per-task value table. The runtime invokes key destructors at task exit for
  up to four passes, allowing destructors to repopulate a key. This TSS API is
  not compiler TLS or C++ `thread_local`.
- Mutex acquisition yields while another task owns the lock. Condition waits
  release the supplied mutex, sleep until signaled, and reacquire it before
  returning. Callers must use a predicate loop. Signal and broadcast make
  waiters runnable without preempting the signaling task.
- libc++ uses the DOS32 TSS API to run its thread-specific cleanup and supports
  `std::notify_all_at_thread_exit`. The C++ guest fixture checks that this
  cleanup runs before a joined worker becomes finished.
- Compiler-generated C++ `thread_local` storage and its object destructors are
  not implemented by this checkpoint. Cancellation, POSIX `pthread` symbols,
  and exiting the process from a worker are also unsupported.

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
  --clang /mnt/build/llvm/powerpc/bin/clang \
  --resource-dir /mnt/build/llvm/dos32/handoff-334/7efb4dfe0582/resource \
  --boot-image /home/blanham/.local/share/chickendos/refs/msdos/6.22/boot.img \
  --cwsdpmi /mnt/build/llvm/dos32/rtti-332/shared-214815a/guest/staged/CWSDPMI.EXE \
  --guest-runner /home/blanham/projects/ChickenDOS/test/dos_tests/msdos_guest.rb \
  --out /mnt/build/llvm/dos32/libcxx-threads/runtime-substrate
```

`libcxx/run.rb` builds the libc++ guest fixture and runtime archive, compiles
the same fixture with exceptions disabled as a header smoke check, and runs
the executable on the same pinned guest. The libc++ build must be configured
with `LIBCXX_ENABLE_THREADS=ON`, `LIBCXX_HAS_DOS32_THREAD_API=ON`, and
`LIBCXX_CXX_ABI=system-libcxxabi`. The fixture covers `std::thread` create,
join and detach, distinct thread IDs/stacks, contended `std::mutex`, condition
variable notify/wait, `std::call_once`, and `std::notify_all_at_thread_exit`.

```sh
ruby llvm/utils/dos32/native/threads/libcxx/run.rb \
  --clang /mnt/build/llvm/powerpc/bin/clang \
  --resource-dir /mnt/build/llvm/dos32/handoff-334/7efb4dfe0582/resource \
  --libcxx-build /mnt/build/llvm/dos32/libcxx-threads/libcxx \
  --boot-image /home/blanham/.local/share/chickendos/refs/msdos/6.22/boot.img \
  --cwsdpmi /mnt/build/llvm/dos32/rtti-332/shared-214815a/guest/staged/CWSDPMI.EXE \
  --guest-runner /home/blanham/projects/ChickenDOS/test/dos_tests/msdos_guest.rb \
  --out /mnt/build/llvm/dos32/libcxx-threads/acceptance
```

The runner stages a private overlay under `acceptance/staged-sdk/lib/dos32`:
the public include root is `include`, and the archive is
`threaded/DOS32THREADS.A`. No shared SDK or compiler resource directory is
modified.
