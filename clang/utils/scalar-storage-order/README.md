# Scalar storage order validation

Run the complete focused suite from the repository root:

```sh
bash clang/utils/scalar-storage-order/run-tests.sh
```

Pass an existing or alternate build directory as the first argument. The script
configures, or reconfigures, an assertions-enabled Clang build with X86,
PowerPC, and ARM targets, builds every executable referenced by the tests
(`clang`, `FileCheck`, `llvm-dwarfdump`, `split-file`, and `not`), discovers all
generated `scalar-storage-order`, `scalar_storage_order`, and `fsso-struct` lit
tests, runs them verbosely, and finishes with `git diff --check`.

Reconfiguration is intentional: an existing cache is not trusted to have
assertions, Clang tests, or all three target backends enabled. The script keeps
the cache's existing generator; `CMAKE_GENERATOR` is used only when creating a
new build directory.

The target families are intentional. X86 exercises reverse big-endian
storage on a little-endian host ABI, including padded x87 values. PowerPC
exercises reverse little-endian storage on a big-endian target and catches
assumptions hidden by testing only the host byte order. ARM covers AAPCS
volatile and packed cross-byte bit-fields, whose access-unit rules differ from
the host ABI.

Before rebasing IA-16 onto this work, record the following baseline:

```sh
git rev-parse HEAD
bash clang/utils/scalar-storage-order/run-tests.sh
```

After the rebase, run the same suite plus the IA-16 target tests. A missing test,
a timeout, or an unavailable required tool is not a passing result. GitHub
Actions are optional; this script is the canonical local acceptance path.
