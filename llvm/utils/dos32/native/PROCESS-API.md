# DOS32 process interfaces

DOS EXEC creates a synchronous child and returns after it exits. It cannot
atomically replace the calling process. `execl`, `execle`, `execv`, and `execve`
therefore fail with `ENOTSUP` without starting a child. `wait` and `waitpid` report
`ECHILD`: this runtime has no asynchronous child to reap. `getppid` returns the
parent PSP segment captured at startup, matching the PSP-based `getpid`.

`<dos32/process.h>` exposes `dos32_spawn_wait(path, command_tail, status)` for
direct synchronous DOS EXEC without a command interpreter. `command_tail` is
the unparsed PSP tail text, excluding the length byte and final carriage return;
it accepts up to 126 bytes. The caller supplies spaces and quoting exactly as
the child should receive them. The function returns zero after EXEC succeeds,
even if DOS reports abnormal child termination. It writes the raw AH=4Dh
termination type and AL exit code to `dos32_process_status.termination_type`
and `.exit_code`. The named termination types are normal (0), Ctrl-C (1),
critical error (2), and TSR (3); unknown values are preserved. A load or
argument error returns -1 and sets `errno`, leaving the result structure
untouched. A successful call preserves the caller's `errno`.

The child inherits the original DOS environment block captured at program
startup; changes made through `environ` are not copied. DOS file handles are
inherited except descriptors marked `FD_CLOEXEC`. To redirect a standard
stream, temporarily use `dup2` to replace descriptor 0, 1, or 2 before calling
`dos32_spawn_wait`, then restore it afterward. The change is process-global;
callers must serialize redirection and the synchronous call against other
threads. DOS handle-count and sharing limits still apply.

`system` invokes the `COMSPEC` interpreter with `/C`, inherits the original DOS
environment and returns the DOS-reported interpreter status in wait-status
encoding. If the current environment differs from the original DOS block,
`system` fails with `ENOTSUP` rather than pass stale variables. Commands longer
than the DOS command tail fail with `E2BIG`. On the pinned MS-DOS 6.22 guest,
COMMAND.COM returns status zero even when an external command exits with status
23; that is the interpreter status and must not be treated as the child's code.
A missing interpreter causes `system(NULL)` to return zero and a command request
to fail with `ENOENT`.
