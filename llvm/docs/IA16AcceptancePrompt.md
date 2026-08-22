# IA-16 acceptance handoff prompt

Use this prompt in a fresh session on the machine that has the checkout,
foreign toolchains, emulators, and hardware access. Replace `EXPECTED_SHA` with
the immutable candidate SHA supplied by the development session.

---

Test `ChickenParts/llvm` branch `agent/ia16-post-acceptance-candidate` at exactly
`EXPECTED_SHA`.

This is an acceptance run, not a development run:

- Do not edit source, regenerate checked-in files, amend, rebase, merge, or open
  a pull request.
- Stop as `INVALID RUN` if the branch does not resolve to `EXPECTED_SHA`, the
  checkout is dirty, or artifacts cannot be tied to that SHA.
- Preserve commands, logs, tool versions, linker maps, object dumps, emulator
  captures, generated binaries, and SHA-256 hashes.
- Do not fix failures during acceptance. Minimize and report them for the next
  development tranche.
- Treat earlier validation claims as superseded. Only results produced from
  this exact candidate count.

Discover the configured remote instead of assuming it is named `origin`:

```sh
set -euo pipefail
cd /path/to/llvm

REMOTE=$(
  git remote -v |
  awk '$2 ~ /ChickenParts\/llvm(\.git)?$/ && $3 == "(fetch)" { print $1; exit }'
)
test -n "$REMOTE"

BRANCH=agent/ia16-post-acceptance-candidate
EXPECTED_SHA=EXPECTED_SHA

git fetch "$REMOTE" "$BRANCH"
test "$(git rev-parse "$REMOTE/$BRANCH")" = "$EXPECTED_SHA"
git checkout -B "$BRANCH" "$REMOTE/$BRANCH"
git reset --hard "$EXPECTED_SHA"
git clean -ffd
test "$(git rev-parse HEAD)" = "$EXPECTED_SHA"
test -z "$(git status --porcelain=v1)"
```

Run the in-tree acceptance suite from a cold build directory:

```sh
rm -rf "$PWD/build-ia16-acceptance"
python3 llvm/utils/ia16/run-acceptance.py \
  --source-dir "$PWD" \
  --build-dir "$PWD/build-ia16-acceptance" \
  --report-dir "$PWD/../ia16-acceptance-results/host" \
  --configure \
  --build-type Release \
  --broad \
  --expected-branch "$BRANCH" \
  --expected-head "$EXPECTED_SHA"
```

`Release` still enables LLVM assertions through the harness and is preferred on
space-constrained hosts. The harness builds LLVM's canonical lit dependency set
without `UnitTests`, then builds Clang and `ld.lld`; the unrelated GCC 16
ObjectTests compile failure must therefore not block acceptance. The aliases
`--source`, `--build`, `--out`, and `--strict-external` are supported.
`--skip-configure` and `--skip-build` may be used only when the corresponding
cache and every required tool already exist.

Before interpreting wider failures, confirm the former rejection signatures no
longer reproduce:

1. `InstrEmitter::EmitCopyFromReg` must not assert in `getRegClassFor` for the
   global `i8` load, zero extension, and compare minimizer.
2. `byte-scheduler-pressure.ll` must not hit a pressure-set overflow/underflow.
3. Near/far `RET16`, `RETI16`, `LRET16`, and `LRETI16` must pass the machine
   verifier with return-register operands.
4. `ia16-cpu-floor-matrix.s` must reject all nine 80186 cases on 8086,
   including `insb` and `outsb`, and reject all 32-bit string-I/O forms before
   80386.
5. The two former expectation-only failures must pass without requiring one
   optimizer-specific instruction sequence.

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
must copy evidence into `$IA16_ACCEPTANCE_REPORT_DIR`. Run configured hooks with:

```sh
python3 llvm/utils/ia16/run-acceptance.py \
  --source "$PWD" \
  --build "$PWD/build-ia16-acceptance" \
  --out "$PWD/../ia16-acceptance-results/external" \
  --skip-configure \
  --skip-build \
  --broad \
  --external \
  --expected-branch "$BRANCH" \
  --expected-head "$EXPECTED_SHA"
```

Use `--strict-external` only when all eight hooks are genuinely configured.
Unset hooks must remain `UNAVAILABLE`; never replace one with a fake passing
command.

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

Return the generated archive and checksum, PASS/FAIL/SKIPPED/UNAVAILABLE counts,
failures grouped by root cause, minimized reproducers, and exactly one verdict:
`ACCEPT`, `CONDITIONAL`, `REJECT`, or `INVALID RUN`. Do not merge the branch.
