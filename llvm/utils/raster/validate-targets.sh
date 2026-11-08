#!/usr/bin/env bash
set -Eeuo pipefail

: "${RASTER_CI_RUN_ROOT:?missing isolated CI directory}"
: "${GITHUB_SHA:?missing triggering commit SHA}"
: "${GITHUB_RUN_ID:?missing workflow run ID}"
: "${GITHUB_RUN_ATTEMPT:?missing workflow run attempt}"
: "${RUNNER_TEMP:?missing disposable runner temporary directory}"
expected_root="$RUNNER_TEMP/llvm/raster-ci/${GITHUB_RUN_ID}-${GITHUB_RUN_ATTEMPT}"
if [[ "$RASTER_CI_RUN_ROOT" != "$expected_root" ]]; then
  echo "Refusing unexpected build root: $RASTER_CI_RUN_ROOT (expected $expected_root)" >&2
  exit 1
fi

SOURCE_DIR="$RASTER_CI_RUN_ROOT/source"
BUILD_DIR="$RASTER_CI_RUN_ROOT/build"
LOG_DIR="$RASTER_CI_RUN_ROOT/logs"
EVIDENCE_DIR="$RASTER_CI_RUN_ROOT/evidence"
source_sha="$(<"$EVIDENCE_DIR/source-sha.txt")"
if [[ "$source_sha" != "$GITHUB_SHA" ]]; then
  echo "Source SHA $source_sha does not match event SHA $GITHUB_SHA" >&2
  exit 1
fi

run_logged() {
  local label="$1" status=0
  shift
  local log_file="$LOG_DIR/$label.log"
  echo "::group::$label"
  if "$@" >"$log_file" 2>&1; then
    tail -n 35 "$log_file" || true
  else
    status=$?
    echo "::error::$label failed with exit status $status"
    sed -n '1,100p' "$log_file" || true
    tail -n 80 "$log_file" || true
    echo "::endgroup::"
    return "$status"
  fi
  echo "::endgroup::"
}

printf 'source_sha=%s\nrun_id=%s\nrun_attempt=%s\n' \
  "$source_sha" "${GITHUB_RUN_ID:-unknown}" "${GITHUB_RUN_ATTEMPT:-unknown}" \
  > "$EVIDENCE_DIR/metadata.txt"
run_logged host-clang-version clang --version
cp "$LOG_DIR/host-clang-version.log" "$EVIDENCE_DIR/host-clang-version.txt"

run_logged configure cmake \
  -S "$SOURCE_DIR/llvm" -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER=clang -DCMAKE_CXX_COMPILER=clang++ \
  -DLLVM_ENABLE_ASSERTIONS=ON -DLLVM_TARGETS_TO_BUILD=X86 \
  -DLLVM_USE_LINKER=lld \
  '-DLLVM_ENABLE_PROJECTS=clang;lld' \
  -DLLVM_INCLUDE_TESTS=ON -DLLVM_BUILD_TOOLS=ON -DLLVM_INCLUDE_UTILS=ON \
  -DLLVM_PARALLEL_LINK_JOBS=1

run_logged target-parser-build cmake --build "$BUILD_DIR" \
  --target TargetParserTests --parallel 2
target_parser_tests="$BUILD_DIR/unittests/TargetParser/TargetParserTests"
if [[ ! -x "$target_parser_tests" ]]; then
  echo "TargetParserTests was not produced at $target_parser_tests" >&2
  exit 1
fi
run_logged target-parser-tests "$target_parser_tests"
printf '%s\n' 'llvm/unittests/TargetParser/TargetParserTests: passed' > "$EVIDENCE_DIR/tests.txt"

source_tests=(
  "$SOURCE_DIR/clang/test/Driver/raster.c"
  "$SOURCE_DIR/clang/test/Driver/raster-sysroot.cpp"
  "$SOURCE_DIR/clang/test/Driver/chickenos.c"
  "$SOURCE_DIR/clang/test/Driver/chickenos-runtime.c"
)
for test_file in "${source_tests[@]}"; do
  if [[ ! -f "$test_file" ]]; then
    echo "Expected Clang driver test is missing: $test_file" >&2
    exit 1
  fi
done
tool_targets=(clang lld clang-headers FileCheck not)
for test_file in "${source_tests[@]}"; do
  if grep -Fq '%split-file' "$test_file"; then
    tool_targets+=(split-file)
    break
  fi
done
run_logged clang-lld-and-test-tools-build cmake --build "$BUILD_DIR" \
  --target "${tool_targets[@]}" --parallel 2
for tool in clang ld.lld FileCheck not llvm-lit; do
  if [[ ! -x "$BUILD_DIR/bin/$tool" ]]; then
    echo "Required newly built tool missing: $BUILD_DIR/bin/$tool" >&2
    exit 1
  fi
done
run_logged clang-driver-tests "$BUILD_DIR/bin/llvm-lit" -sv "${source_tests[@]}"
printf '%s\n' 'Clang Raster and ChickenOS Driver lit tests: passed' >> "$EVIDENCE_DIR/tests.txt"

probe_source="$EVIDENCE_DIR/raster-c23-probe.c"
cat > "$probe_source" <<'EOF'
struct raster_probe {
  unsigned char byte;
  unsigned long long word;
};

#if !defined(__STDC_VERSION__) || __STDC_VERSION__ < 202311L
#error "C23 mode was not enabled"
#endif

static_assert(sizeof(void *) == 8, "Raster userland target must be 64-bit");
constexpr unsigned long long raster_constant = 23;

int raster_probe(struct raster_probe *value) {
  return (int)(value->byte + value->word + raster_constant);
}
EOF
mcxe_object="$EVIDENCE_DIR/raster-mcxe.o"
mlibc_object="$EVIDENCE_DIR/raster-mlibc.o"
run_logged compile-mcxe-probe "$BUILD_DIR/bin/clang" \
  --target=x86_64-unknown-raster-mcxe -std=c23 -Wall -Wextra -Werror \
  -ffreestanding -nostdlibinc \
  -c "$probe_source" -o "$mcxe_object"
run_logged compile-mlibc-probe "$BUILD_DIR/bin/clang" \
  --target=x86_64-unknown-raster-mlibc -std=c23 -Wall -Wextra -Werror \
  -ffreestanding -nostdlibinc \
  -c "$probe_source" -o "$mlibc_object"

python3 - "$mcxe_object" "$mlibc_object" > "$EVIDENCE_DIR/elf-probes.txt" <<'PY'
import pathlib
import sys

expected = {"EI_CLASS": 2, "EI_DATA": 1, "EI_OSABI": 0,
            "e_type": 1, "e_machine": 62}
for filename in sys.argv[1:]:
    path = pathlib.Path(filename)
    data = path.read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF":
        raise SystemExit(f"{path}: not a valid ELF object")
    order = "little" if data[5] == 1 else "big" if data[5] == 2 else None
    if order != "little":
        raise SystemExit(f"{path}: expected little-endian ELF, observed EI_DATA={data[5]}")
    actual = {"EI_CLASS": data[4], "EI_DATA": data[5], "EI_OSABI": data[7],
              "e_type": int.from_bytes(data[16:18], order),
              "e_machine": int.from_bytes(data[18:20], order)}
    if actual != expected:
        raise SystemExit(f"{path}: expected {expected}, observed {actual}")
    print(f"{path.name}: ELF64, X86-64, OSABI System V (compile-only object)")
PY
cat "$EVIDENCE_DIR/elf-probes.txt"
printf '%s\n' 'C23 compile-only probes for mcxe and mlibc: passed' >> "$EVIDENCE_DIR/tests.txt"

run_logged built-clang-version "$BUILD_DIR/bin/clang" --version
cp "$LOG_DIR/built-clang-version.log" "$EVIDENCE_DIR/built-clang-version.txt"
sha256sum "$BUILD_DIR/bin/clang" "$BUILD_DIR/bin/ld.lld" \
  "$BUILD_DIR/bin/FileCheck" "$mcxe_object" "$mlibc_object" \
  > "$EVIDENCE_DIR/sha256.txt"
cat >> "$EVIDENCE_DIR/metadata.txt" <<'EOF'
validation_scope=TargetParser unit tests, selected Clang driver lit tests, C23 compile-only probes, ELF header checks
native_executable_link=not_attempted (Raster SDK inputs are not required for this gate)
guest_execution=not_attempted
EOF
printf '%s\n' 'runner_storage=disposable container-local RUNNER_TEMP; no shared /mnt/build/llvm host mount is available' >> "$EVIDENCE_DIR/metadata.txt"

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    printf '%s\n' '## Raster dual-target validation' ''
    printf '%s\n' "- Source SHA: $source_sha"
    printf '%s\n' "- Built compiler: $(head -n 1 "$EVIDENCE_DIR/built-clang-version.txt")"
    printf '%s\n' '- Unit and driver regression tests: passed'
    printf '%s\n' '- C23 compile-only probes: passed for mcxe and mlibc; both objects are ELF64 X86-64 with System V OSABI'
    printf '%s\n' '- Native executable linking and guest execution: not attempted'
    printf '%s\n' '- Storage: disposable container-local RUNNER_TEMP; this Coop runner has no shared /mnt/build/llvm host mount'
    printf '%s\n' "- Evidence: $EVIDENCE_DIR"
  } >> "$GITHUB_STEP_SUMMARY"
fi
