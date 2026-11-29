# DOS32 process interfaces

DOS EXEC creates a synchronous child and returns after it exits. It cannot
atomically replace the calling process. `execl`, `execle`, `execv`, and `execve`
therefore fail with `ENOTSUP` without starting a child. `wait` and `waitpid` report
`ECHILD`: this runtime has no asynchronous child to reap. `getppid` returns the
parent PSP segment captured at startup, matching the PSP-based `getpid`.

`system` invokes the `COMSPEC` interpreter with `/C`, inherits the original DOS
environment and returns the DOS-reported interpreter status in wait-status
encoding. If the current environment differs from the original DOS block,
`system` fails with `ENOTSUP` rather than pass stale variables. Commands longer
than the DOS command tail fail with `E2BIG`. On the pinned MS-DOS 6.22 guest,
COMMAND.COM returns status zero even when an external command exits with status
23; that is the interpreter status and must not be treated as the child's code.
A missing interpreter causes `system(NULL)` to return zero and a command request
to fail with `ENOENT`.
