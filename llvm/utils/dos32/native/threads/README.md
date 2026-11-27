# Experimental DOS32 cooperative threading substrate

This directory is an opt-in runtime experiment for LLVM's native
`i386-pc-msdos` target. It provides an internal C interface, separate stacks,
create/join/yield, one per-task user-data pointer, and cooperative mutex and
condition-variable operations. It does not change the default DOS32 runtime or
the existing single-threaded SDK profile.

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

- The main task is created implicitly with id zero. The runtime supports up to
  seven additional joinable tasks, with a 16 KB default stack per task.
- Each task has its own stack and saved i386 callee-saved registers. The
  context switch does not save x87 or SIMD state.
- `dos32_thread_get_specific` and `dos32_thread_set_specific` access one
  pointer in the task control block. It is cleared when `join` reclaims that
  task's stack and control block. This is not compiler TLS or C++
  `thread_local`; it has no key table or destructor callbacks.
- Mutex acquisition yields while another task owns the lock. Condition waits
  release the supplied mutex, sleep until signaled, and reacquire it before
  returning. Callers must use a predicate loop. Signal and broadcast make
  waiters runnable without preempting the signaling task.
- Detached tasks, cancellation, timed waits, recursive mutexes, process exit
  from a worker, POSIX `pthread` symbols, libc++ `std::thread`, C++ static TLS,
  and thread-exit destructors are not implemented.
- The internal lazy initialization only installs the main task control block;
  it does not provide `pthread_once` or `std::call_once`.

The runtime archive is built and linked only by the test runner. It is not
installed into the SDK, and the public native driver does not select it. That
keeps the currently qualified single-threaded path intact while this lower
layer is exercised independently.

## Guest acceptance fixture

`run.rb` builds the runtime archive and fixture with Clang, LLD, `llvm-ar`, and
Ninja, then runs it on the pinned MS-DOS 6.22 and CWSDPMI r5 guest. The fixture
checks contended locks, condition-variable signal and broadcast, separate
stacks, task-specific data, return values, stale handles, and repeated
create/join reuse. It exits with status 37 and writes `DOS32 THREADS PASS`.

The runner accepts explicit paths so it can use the existing staged SDK and
guest handoff without reconfiguring the shared build:

```sh
ruby llvm/utils/dos32/native/threads/run.rb \
  --clang /mnt/build/llvm/powerpc/bin/clang \
  --resource-dir /mnt/build/llvm/dos32/handoff-334/7efb4dfe0582/resource \
  --boot-image /home/blanham/.local/share/chickendos/refs/msdos/6.22/boot.img \
  --cwsdpmi /mnt/build/llvm/dos32/rtti-332/shared-214815a/guest/staged/CWSDPMI.EXE \
  --guest-runner /home/blanham/projects/ChickenDOS/test/dos_tests/msdos_guest.rb \
  --out /mnt/build/llvm/dos32/threads-347
```
