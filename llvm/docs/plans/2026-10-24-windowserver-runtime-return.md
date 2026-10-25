# WindowServer compile boundary while resuming original runtime packaging

The maintained source-preserving WindowServer build was retried with shared
Clang `70edf71a07f3228cb874a99c5ee41d570bd5d2ef`, the existing DEVELOP/O0
profile and its six configured GNU/NeXT declaration modes. The unchanged
archive target still fails on seven object rules with sixteen diagnostics,
matching #167. It cannot reach the final link against #217's qualified static
runtime until this compile boundary is resolved.

Commands and evidence:

```sh
ninja -C /mnt/build/llvm/next-compiler-compatibility-20261014/windowserver-shared-build \
  -j6 -k0 nextstep-windowserver-archives
```

`/mnt/build/llvm/next217-return-20261024/windowserver-complete-boundary.log`
retains the full warnings/errors. `WINDOWSERVER-BOUNDARY.json` records the
compiler hash, exact diagnostics, diagnostic object hashes and source-identity
verification. All **326** current staged original inputs match both their
manifest hashes and original source files.

A separate authored Ninja graph repeats only those seven original object
recipes with the existing opt-in `-fgnu-knr-calls` mode appended. All original
flags, headers and C bytes are preserved; object outputs go into a diagnostic
directory. The maintained CMake configuration is not changed. Six units now
compile: `vm/arguments.c`, `device/mark.c`, `graphics/strokeops.c`,
`graphics/pathpriv.c`, `fonts/cacheimpl.c` and `fonts/fontshow.c`.

The remaining failure is the explicit `msg_send` prototype constraint in
`product/machportdevice.c:201`: `NXPrintPageMessage *` is passed where
`msg_header_t *` is required. The K&R mode deliberately leaves real prototypes
strict. It also retains the visible too-few-arguments warnings for
`DisposeEntry` and `FreeHdr`; it does not create their missing arguments,
correct matrix storage, convert fixed coordinates numerically, or supply a
missing return value. Those original runtime contracts remain tracked in #167.

The diagnostic commands/graph/log are `knr-commands.json`, `knr-probe.ninja`
and `knr-probe.log` under the same evidence directory. These are compiler
boundary results, not full archive, WindowServer link, PS.VM, startup, event-ABI
or rendering/input acceptance. No prototype warning downgrade, original-source
edit, adapter, stage switch, invented alias or guest run was introduced.

The independent next gate remains #217's maintained import/check/package
interface for the already guest-qualified original archive and matching CSU.
It can proceed without disguising these WindowServer compile failures.
