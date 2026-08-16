# Scalar storage order validation

Run the complete focused suite from the repository root:

```sh
bash clang/utils/scalar-storage-order/run-tests.sh
```

Pass an existing or alternate build directory as the first argument. The script
configures an assertions-enabled Clang build with X86, PowerPC, and ARM
targets when needed, builds the tools used by the tests, discovers all generated
`scalar-storage-order` and `fsso-struct` lit tests, runs them verbosely, and
finishes with `git diff --check`.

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
