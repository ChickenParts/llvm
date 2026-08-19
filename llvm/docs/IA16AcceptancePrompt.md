# IA-16 local testing and acceptance prompt

Copy the prompt below into a fresh agent session that has shell access to the
machine containing the checkout, emulators, and foreign toolchains. Replace the
single `EXPECTED_SHA` placeholder with the immutable commit supplied at
handoff.

---

You are performing testing and acceptance of the LLVM IA-16 compiler target in
`ChickenParts/llvm`.

## Non-negotiable rules

- This is an acceptance run, not a development run. Do not edit source files,
  regenerate checked-in files, amend commits, rebase, merge, or open a pull
  request.
- Test exactly branch `agent/ia16-acceptance-candidate` at commit
  `EXPECTED_SHA`.
- Stop and report a provenance failure if the remote branch does not resolve to
  that exact SHA, the checkout is dirty, or a generated artifact cannot be tied
  to that SHA.
- Run commands now; do not merely propose tests.
- Preserve every command, log, version, configuration file, linker map,
  emulator capture, generated object, executable image, and SHA-256.
- Change only one variable at a time when reducing a failure.
- Do not classify a missing tool or bad environment as a compiler failure.
- Do not fix failures during this run. Produce minimal reproducers and report
  them back for the next code tranche.

## 1. Prepare the exact checkout

```sh
set -euo pipefail
cd /path/to/llvm

git fetch origin agent/ia16-acceptance-candidate
git checkout agent/ia16-acceptance-candidate
git reset --hard EXPECTED_SHA
git clean -ffd

test "$(git rev-parse HEAD)" = "EXPECTED_SHA"
test -z "$(git status --porcelain)"
```

Record host OS, architecture, available RAM and disk space, Git version, CMake,
Ninja, Python, host C/C++ compilers, and every external tool/emulator version.

## 2. Run mandatory in-tree acceptance

Run the repository harness with assertions, the complete focused IA-16 suites,
the broad X86 CodeGen and MC suites, and one million randomized physical-address
and segmented-`memmove` cases:

```sh
python3 llvm/utils/ia16/run-acceptance.py \
  --configure \
  --broad \
  --expected-branch agent/ia16-acceptance-candidate \
  --expected-head EXPECTED_SHA
```

Do not discard the report when a gate fails. Continue through independent gates
when the harness permits it.

## 3. Configure foreign-tool and execution hooks

Create standalone commands or scripts outside the source checkout for every
available gate. Each command must return zero only when its entire assigned
matrix passes, and must copy evidence into
`$IA16_ACCEPTANCE_REPORT_DIR`.

Set as many of these as the machine can genuinely execute:

```sh
export IA16_WATCOM_TEST_CMD='/absolute/path/test-watcom.sh'
export IA16_JWLINK_TEST_CMD='/absolute/path/test-jwlink.sh'
export IA16_MASM_TEST_CMD='/absolute/path/test-masm-link.sh'
export IA16_GNU_BINUTILS_TEST_CMD='/absolute/path/test-gnu-ia16.sh'
export IA16_DOSBOX_TEST_CMD='/absolute/path/test-dosbox-x.sh'
export IA16_QEMU_TEST_CMD='/absolute/path/test-qemu.sh'
export IA16_86BOX_TEST_CMD='/absolute/path/test-86box.sh'
export IA16_REAL_HW_TEST_CMD='/absolute/path/test-real-hardware.sh'
```

Then run:

```sh
python3 llvm/utils/ia16/run-acceptance.py \
  --broad \
  --external \
  --expected-branch agent/ia16-acceptance-candidate \
  --expected-head EXPECTED_SHA
```

Use `--require-external` only on a machine where all eight hooks are configured.
An unset hook must remain explicitly skipped; do not substitute a fake passing
command.

## 4. Required test matrix

Follow `llvm/docs/IA16AcceptanceTesting.md` in full. At minimum cover:

- 8086, 80186, 80286, and 80386-in-16-bit-mode CPU floors;
- tiny, small, medium, compact, and large memory models;
- `-O0`, `-O1`, `-O2`, `-Os`, and `-Oz`;
- near, far, and huge data and function pointers;
- direct and indirect calls, returns, varargs, structure passing, interrupt and
  every other implemented calling convention;
- 8-, 16-, 32-, and 64-bit arithmetic and runtime helpers;
- soft float and every implemented x87 generation;
- same- and cross-address-space `memcpy`, `memmove`, and `memset`, including
  overlap, segment aliases, volatile access, zero length, 64 KiB length, 64 KiB
  boundary crossing, and physical-address wrap;
- LLVM ELF and OMF objects consumed by LLVM and foreign linkers;
- Open Watcom C/WASM, JWlink, MASM/Microsoft LINK, and GNU IA-16 interoperability
  where the tools are available;
- static libraries with mixed producers and multiple member orders;
- relocation bytes and object records, not only linker exit status;
- BIOS option ROM, MBR/boot sector, DOS `.COM`, MZ `.EXE`, and DOS-extender
  images;
- DOSBox-X, QEMU, 86Box, and real hardware as available.

Use unique build markers in every image. Validate option-ROM and boot-sector
headers/checksums, MZ relocation tables, COM origin assumptions, final image
sizes, linked bytes, serial markers, DOS exit codes, and machine state after
return.

## 5. Known boundaries to verify rather than conceal

- Segmented atomic operations are currently expected to fail with the stable
  documented unsupported diagnostic. A crash, hang, or silently non-atomic
  lowering is a compiler failure.
- Exercise the IA-16 byte-register path through MachineCSE and register
  allocation. Any use of SI, DI, BP, or SP as an encodable byte register is a
  compiler failure.
- Inspect every genuine four-byte relocation. Mapping it to a 16-bit relocation
  or truncating it silently is a release-blocking object-writer failure.
- Exercise arbitrary typed huge-pointer arithmetic and dereference, not only
  byte loops emitted for memory intrinsics. Missing normalization, bad alias
  comparisons, or failure across a 64 KiB boundary is a compiler failure.

## 6. Failure reduction and classification

For every failure, preserve the original artifact first. Then create the
smallest reproducer without changing the tested compiler. Record:

1. classification: frontend, CodeGen, object writer, linker, runtime, emulator,
   environment, harness, or documented unsupported;
2. exact command and working directory;
3. input source/object/image SHA-256;
4. compiler and consumer-tool SHA-256/version;
5. CPU, memory model, optimization level, object format, and calling convention;
6. expected result;
7. actual result, exit status, diagnostics, bytes, register state, or trace;
8. whether it reproduces twice from a fresh process and fresh artifact copy;
9. the earliest pipeline phase where expected and actual output diverge;
10. paths to all logs, maps, captures, screenshots, and minimized files.

Do not group unrelated failures together.

## 7. Return package

Return all of the following to the development session:

- the generated `*.tar.gz` acceptance archive;
- its `*.sha256` file;
- `manifest.json`;
- `provenance.json`;
- `tool-hashes.json`;
- `summary.md`;
- every external result file and log;
- a concise failure table using this schema:

```text
ID | Classification | Matrix cell | First bad phase | Reproducer | Expected | Actual | Repeatable | Evidence path
```

End with exactly one decision:

- `ACCEPT`: every required gate passed and none was skipped;
- `CONDITIONAL`: in-tree gates passed but named external gates were unavailable;
- `REJECT`: one or more reproducible required gates failed;
- `INVALID RUN`: provenance, environment, or harness failure prevented a valid
  assessment.

Do not merge the branch. Report the evidence and wait for the next development
tranche.

---
