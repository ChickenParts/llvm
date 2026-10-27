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

`ServerSyscallExtendedTargets.cmake` independently enables the sixteen-wrapper
profile with `NEXT_ENABLE_ORIGINAL_LIBC_SERVER_SYSCALLS_EXTENDED`. It writes to
`libc-server-syscalls-extended` and uses its own archive, receipt and pinned
manifest. It does not enable or replace the twelve-wrapper profile. The added
original sources are `execv.s`, `execve.s`, `setreuid.s` and `setregid.s`.
The raw objects define sixteen providers; their external closure is `cerror`
and `_environ`. `execv.o` additionally references `_execve`, which the same
archive supplies. Pass `--extended` to the finalizer for a live verification.

The original `libc/next/csu/Makefile` applies `indr -n` with `libc/IND_LIST`
to startup objects, and the original `libc/Makefile` applies `indr` to the
library. In the diagnostic server replay against the existing imported runtime,
its `INDR00055.o` supplies the `_environ` indirection to the `__environ` defined
by the imported `pscrt0.o`. The raw `execv.o` triggers that existing member;
no new alias or global is supplied by this profile. The four added providers
are selected from the new archive. The replay's final link still has 23 unrelated
undefined symbols, so this observation is not a runtime qualification.

`RpcHostnameSyscallTargets.cmake` is a separate default-off one-wrapper profile
for the RPC closure, enabled with `NEXT_ENABLE_ORIGINAL_LIBC_RPC_HOSTNAME`.
It builds the unchanged `gethostname.s` using the same CPP and native MC recipe,
in `libc-rpc-hostname`, with an independent pinned manifest, archive and
receipt. Its only definition is `_gethostname` and its external dependency is
`cerror`. Live receipt verification uses the finalizer's `--hostname` option.
The finalizer also reconstructs the deterministic archive with the recorded
archiver and compares every byte, including the Darwin symbol index. This
profile makes no claim about the remaining RPC closure or guest behavior.
Run `test-libc-rpc-hostname-recovery.rb BUILD_DIR` outside Ninja against a
disposable configured build to test regeneration after evidence is removed.
