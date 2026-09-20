# ChickenDOS native sanitizer handoff

Issue [#47](https://github.com/ChickenParts/llvm/issues/47) is a missing host
runtime dependency: the original assertions-enabled compiler build configured
`LLVM_ENABLE_RUNTIMES` empty. Its ASan link failed for missing
`libclang_rt.asan_static.a` and `libclang_rt.asan.a`.

## Published local package (2026-09-20)

- Handoff root: `/mnt/build/chickendos-host-sanitizers-7f325523`
- Compiler: `install/bin/clang` beneath that root; `clang++` is also provided.
- Compiler revision: `7f32552344279fd845d0d4ecae1d4a985e0441fd`, LLVM 23,
  Release with assertions; copied byte-for-byte from the original build.
- Compiler SHA256: `5d70824f5a6c543c59b60ff4b492609383fafdc9e4028757e98cde27ff291945`.
- Runtime revision: `236a8b484187518da210ed26f7ecabab46fc68db`, Release,
  x86_64-unknown-linux-gnu only, ASan, UBSan (standalone and minimal), libFuzzer,
  builtins, per-target runtime directories.
- Runtime source: `/mnt/build/llvm-host-sanitizer-handoff-20260919`;
  build: `build` beneath the handoff root. Full CMake configuration is retained
  in `install/BUILD-CMAKE-CACHE.txt`.
- `install/MANIFEST.json` records compiler version, runtime revision, configuration
  and all payload file SHA256 hashes, symlink targets, and verification results.
- Manifest SHA256: `ca86af17a9cf5757945dc8d6dd3d9181268f8704e8098314fa427e27c1acae91`.
- The install tree is read-only. Future changes require a new handoff directory.
  The original shared compiler was not modified. Build/evidence directories remain
  writable for inspection and additional checks.

The original runtime revision fails to build against this host's
`linux-glibc-devel-7.2-2.1` because it includes the removed `linux/scc.h`.
The selected runtime revision contains upstream fix `3dc4fd6dd411`.
This is a mixed-revision LLVM 23 package; compatibility was checked with the
probes below, not a complete sanitizer test suite. It uses the host's libc,
libstdc++, zlib and zstd; it is not a portable Linux sysroot or DOS-target runtime.

## Consumer invocation

From `/mnt/build/chickendos-postvcfmw-cga-test`, retain the requested flags and
select the new immutable compiler path:

```sh
/mnt/build/chickendos-host-sanitizers-7f325523/install/bin/clang \
  -std=gnu23 -g -O1 -fno-omit-frame-pointer \
  -fsanitize=address,undefined -fno-sanitize-recover=all \
  tools/cga_pack.c -o /mnt/build/chickendos-host-sanitizers-7f325523/evidence/cga_pack-sanitized
```

The original command was reproduced failing; the equivalent command with the
new compiler and a separate evidence output linked successfully. No sanitizer
flags were removed and no system Clang substituted. No ChickenDOS CI changes
are included.

## Reproduction and acceptance

With the runtime source checked out at the pin above and the original compiler
build retained, use a **new** output root:

```sh
bash llvm/utils/host-sanitizer-handoff/build.sh \
  /path/to/pinned/source /mnt/build/chickendos-toolchain/build-assert \
  /mnt/build/new-host-sanitizer-handoff 4
ruby llvm/utils/host-sanitizer-handoff/verify.rb \
  /mnt/build/new-host-sanitizer-handoff/install/bin/clang \
  /mnt/build/chickendos-postvcfmw-cga-test/tools/cga_pack.c \
  /mnt/build/new-host-sanitizer-handoff/evidence/verification
ruby llvm/utils/host-sanitizer-handoff/seal.rb /mnt/build/new-host-sanitizer-handoff
```

The build helper requires HEAD to match the documented runtime pin by default;
its optional fifth argument explicitly selects a different full commit SHA for
future handoffs. Both staged/unstaged changes and untracked files (including
ignored files) in `compiler-rt`, `cmake`, or `llvm/cmake` are rejected. Run these
helpers from a separate checkout when their own revision is newer than the
runtime source pin.

Verification records the resolved compiler path and a SHA256/symlink snapshot
of the install payload. Sealing requires that same compiler and unchanged
payload, all twelve distinct named checks, and a completed verification run.
`MANIFEST.json` and `BUILD-CMAKE-CACHE.txt` are publication metadata excluded
from the pre-seal payload snapshot. This prevents accidentally publishing stale
or wrong-compiler evidence; it is not an adversarial evidence-signing protocol.
The already published package and its manifest hash above remain unchanged;
additional verification is retained in `evidence/verification-bound`.

Ninja builds and installs compiler-rt. Ruby drives the independent smoke probes;
there are no command timeouts. Twelve checks passed:

- CGA tool links with the requested flags and packs a black 192000-byte RGB
  fixture into exactly 16384 zero bytes.
- ASan detects a deliberate heap buffer overflow with a failing process exit.
- UBSan detects signed overflow, both combined with ASan and standalone.
- `scalar_storage_order("big-endian")` produces the expected four memory bytes
  and round-trips the integer under ASan/UBSan.
- libFuzzer links and completes 100 runs with ASan/UBSan enabled.

Logs, commands and exit codes are in `evidence/verification/results.json` and
adjacent logs. The compiler hash matches the original shared compiler exactly.
These are host handoff acceptance probes, not broad compiler correctness claims.
