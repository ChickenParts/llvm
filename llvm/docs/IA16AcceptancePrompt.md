# IA-16 acceptance handoff prompt

Use this prompt in a fresh session on the machine that has the checkout,
foreign toolchains, emulators, and hardware access. Replace both
`CANDIDATE_BRANCH` and `EXPECTED_SHA` with the branch and full lowercase
40-digit commit SHA supplied by the development session.

The current candidate is named in `IA16ReleaseBlockerStatus.md`; this generic
prompt deliberately does not hard-code a release branch so that an old copy
cannot silently certify a superseded compiler.

---

Test `ChickenParts/llvm` branch `CANDIDATE_BRANCH` at exactly `EXPECTED_SHA`.

This is an acceptance run, not a development run:

- Do not edit source, regenerate checked-in files, amend, rebase, merge, or open
  a pull request.
- Stop as `INVALID RUN` if the remote branch does not resolve to
  `EXPECTED_SHA`, the checkout is dirty, or any artifact cannot be tied to that
  SHA.
- Preserve commands, logs, tool versions, linker maps, object dumps, emulator
  captures, generated binaries, and SHA-256 hashes.
- Do not fix failures during acceptance. Preserve the original failure, then
  minimize and report it for the next development tranche.
- Treat all earlier validation claims as superseded. Only evidence produced
  from this exact candidate counts.
- Run the combined release wrapper. The lower-level `run-acceptance.py` harness
  by itself is not sufficient release evidence because it does not certify the
  retained 2,880-cell compiler matrix.

Discover the configured remote instead of assuming it is named `origin`:

```sh
set -euo pipefail
cd /path/to/llvm

REMOTE=$(
  git remote -v |
  awk '$2 ~ /ChickenParts\/llvm(\.git)?$/ && $3 == "(fetch)" { print $1; exit }'
)
test -n "$REMOTE"

BRANCH=CANDIDATE_BRANCH
EXPECTED_SHA=EXPECTED_SHA
printf '%s\n' "$EXPECTED_SHA" | grep -Eq '^[0-9a-f]{40}$'

git fetch --no-tags "$REMOTE" "$BRANCH"
test "$(git rev-parse "$REMOTE/$BRANCH")" = "$EXPECTED_SHA"
git checkout -B "$BRANCH" "$REMOTE/$BRANCH"
git reset --hard "$EXPECTED_SHA"
git clean -ffd
test "$(git rev-parse HEAD)" = "$EXPECTED_SHA"
test "$(git branch --show-current)" = "$BRANCH"
test -z "$(git status --porcelain=v1)"
```

Run the complete in-tree and retained-artifact acceptance suite from a cold
build directory:

```sh
BUILD_DIR="$PWD/../llvm-build-ia16-$EXPECTED_SHA"
REPORT_DIR="$PWD/../ia16-release-results/$EXPECTED_SHA"

rm -rf "$BUILD_DIR"
test ! -e "$REPORT_DIR"
test ! -e "$REPORT_DIR.tar.gz"
test ! -e "$REPORT_DIR.tar.gz.sha256"

python3 llvm/utils/ia16/run-release-acceptance.py \
  --source-dir "$PWD" \
  --build-dir "$BUILD_DIR" \
  --report-dir "$REPORT_DIR" \
  --configure \
  --require-cold-build \
  --build-type Release \
  --broad \
  --external \
  --property-cases 1000000 \
  --expected-branch "$BRANCH" \
  --expected-head "$EXPECTED_SHA"
```

`Release` still enables LLVM assertions through the harness and is preferred on
space-constrained hosts. The combined wrapper:

1. validates the pinned branch, SHA, and clean checkout;
2. performs the assertions-enabled LLVM, Clang, LLD, MC, object-tool, broad X86,
   property, and configured external gates;
3. runs all 2,880 CPU/model/optimization/debug/format/float matrix cells;
4. verifies the exact matrix schema and ordering;
5. verifies the built tool hashes and every retained object, log, and
   disassembly by path, regular-file type, size, and SHA-256; and
6. emits one combined manifest, summary, archive, and checksum.

`--skip-configure` and `--skip-build` are development conveniences only. Do not
use them for a release candidate. Add `--require-external` only when all eight
external hooks below are genuinely configured and complete.

External hooks:

```text
IA16_WATCOM_TEST_CMD
IA16_JWLINK_TEST_CMD
IA16_MASM_TEST_CMD
IA16_GNU_BINUTILS_TEST_CMD
IA16_DOSBOX_TEST_CMD
IA16_QEMU_TEST_CMD
IA16_86BOX_TEST_CMD
IA16_REAL_HW_TEST_CMD
```

Each hook must return zero only when its complete assigned matrix passes and
must copy its evidence into `$IA16_ACCEPTANCE_REPORT_DIR`. Unset hooks must
remain `UNAVAILABLE`; never replace one with a fake passing command. When all
eight hooks are available, repeat the canonical command with
`--require-external` added. A run without every required external gate may be
`CONDITIONAL`, but it cannot be `ACCEPT`.

Before interpreting wider failures, confirm the former rejection signatures no
longer reproduce:

1. `InstrEmitter::EmitCopyFromReg` must not assert in `getRegClassFor` for the
   global `i8` load, zero extension, and compare minimizer.
2. `byte-scheduler-pressure.ll` must not hit a pressure-set overflow or
   underflow.
3. Near/far `RET16`, `RETI16`, `LRET16`, and `LRETI16` must pass the machine
   verifier with return-register operands.
4. `ia16-cpu-floor-matrix.s` must reject all nine 80186 cases on 8086,
   including `insb` and `outsb`, and reject all 32-bit string-I/O forms before
   80386.
5. The two former expectation-only failures must pass without requiring one
   optimizer-specific instruction sequence.

Follow `IA16AcceptanceTesting.md`, `IA16InteroperabilityTesting.md`, and
`IA16HugePointerSemantics.md`. Re-run the full acceptance root-cause probes:

1. OMF communal/LIDATA overflow handling and full toolchain compilation.
2. Genuine four-byte ELF and OMF relocations without narrowing.
3. Arbitrary typed AS4 huge-pointer operations, not only memory loops.
4. Byte-register MachineCSE and register-allocation paths.
5. GNU IA-16 ELF identity and foreign `ia16-elf-ld` consumption.
6. 8086, 80186, 80286, and 80386 assembler CPU floors.
7. Watcom, JWlink, and MASM-family OMF consumers now that Clang can reach
   object emission.

After the wrapper exits, preserve:

- `$REPORT_DIR`;
- `$REPORT_DIR.tar.gz`;
- `$REPORT_DIR.tar.gz.sha256`;
- the exact environment used by every external hook; and
- any external evidence copied into the report.

Return the archive and checksum, PASS/FAIL/SKIPPED/UNAVAILABLE counts, failures
grouped by root cause, minimized reproducers, and exactly one verdict:
`ACCEPT`, `CONDITIONAL`, `REJECT`, or `INVALID RUN`. Do not merge or repoint the
candidate branch.
