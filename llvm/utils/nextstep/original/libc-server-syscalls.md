# Original WindowServer syscall providers

`ServerSyscallProviderTargets.cmake` is default off. Its bounded archive covers
only the twelve original next/sys veneers selected by the baseline server graph;
it is not a complete syscall library or guest-runtime qualification. The fresh C
providers may introduce additional syscall dependencies, which require separate
selection and validation.

The receipt records the inputs, commands, tools, objects and archive at build
time. Its existence is not proof that these inputs still match. Consumers must
run `finalize-libc-server-syscalls.rb` with `--verify` and the same ten arguments
used by the Ninja finalization command to recheck source identity, symbols,
object evidence, archive membership and bytes, and receipt identity.

Ninja can reject a missing explicit tool or helper dependency during graph
loading before it schedules receipt invalidation. Likewise, CMake can fail
before it reaches this module. In either case an old receipt can remain: it is
an as-built record, and a live verification is required before use.

The test targets are `nextstep-test-original-libc-server-syscalls` and
`nextstep-test-original-libc-server-syscall-artifacts`. The latter exercises
real object, archive padding, and receipt tampering in a temporary copy.
