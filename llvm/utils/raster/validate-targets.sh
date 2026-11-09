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
  -C "$SOURCE_DIR/clang/cmake/caches/RasterBuiltins.cmake" \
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
tool_targets=(clang lld clang-headers FileCheck not count llvm-config llvm-nm llvm-ar)
for test_file in "${source_tests[@]}"; do
  if grep -Fq '%split-file' "$test_file"; then
    tool_targets+=(split-file)
    break
  fi
done
run_logged clang-lld-and-test-tools-build cmake --build "$BUILD_DIR" \
  --target "${tool_targets[@]}" --parallel 2
for tool in clang ld.lld FileCheck not count llvm-config llvm-lit llvm-nm llvm-ar; do
  if [[ ! -x "$BUILD_DIR/bin/$tool" ]]; then
    echo "Required newly built tool missing: $BUILD_DIR/bin/$tool" >&2
    exit 1
  fi
done
run_logged clang-driver-tests "$BUILD_DIR/bin/llvm-lit" -sv "${source_tests[@]}"
printf '%s\n' 'Clang Raster and ChickenOS Driver lit tests: passed' >> "$EVIDENCE_DIR/tests.txt"

builtin_targets=(
  builtins-x86_64-unknown-raster-mcxe
  builtins-x86_64-unknown-raster-mlibc
)
export CMAKE_BUILD_PARALLEL_LEVEL=2
for builtin_target in "${builtin_targets[@]}"; do
  run_logged "raster-builtins-build-$builtin_target" cmake --build "$BUILD_DIR" \
    --target "$builtin_target" --parallel 2
done

run_logged raster-builtins-cache-check python3 - "$BUILD_DIR" <<'PY'
from pathlib import Path
import sys

build = Path(sys.argv[1]).resolve()
required_flags = (
    "-mno-red-zone", "-ffreestanding", "-fno-stack-protector",
    "-fno-sanitize=all", "-fno-lto", "-fno-unwind-tables",
    "-fno-asynchronous-unwind-tables",
)
for triple in (
    "x86_64-unknown-raster-mcxe",
    "x86_64-unknown-raster-mlibc",
):
    cache = build / "runtimes" / f"builtins-{triple}-bins" / "CMakeCache.txt"
    if not cache.is_file():
        raise SystemExit(f"Missing target builtins CMake cache: {cache}")
    values = {}
    for line in cache.read_text().splitlines():
        if line.startswith("//") or not line or "=" not in line or ":" not in line:
            continue
        key_type, value = line.split("=", 1)
        key = key_type.split(":", 1)[0]
        values[key] = value
    expected = {
        "CMAKE_SYSTEM_NAME": "Generic",
        "CMAKE_SYSROOT": "",
        "CMAKE_TRY_COMPILE_TARGET_TYPE": "STATIC_LIBRARY",
        "CMAKE_SYSTEM_PROCESSOR": "x86_64",
        "CMAKE_C_COMPILER_TARGET": triple,
        "CMAKE_ASM_COMPILER_TARGET": triple,
        "LLVM_DEFAULT_TARGET_TRIPLE": triple,
        "LLVM_ENABLE_PER_TARGET_RUNTIME_DIR": "ON",
        "COMPILER_RT_DEFAULT_TARGET_ONLY": "ON",
        "COMPILER_RT_BAREMETAL_BUILD": "ON",
        "COMPILER_RT_BUILTINS_ENABLE_PIC": "ON",
        "COMPILER_RT_INCLUDE_TESTS": "OFF",
    }
    for key, value in expected.items():
        if values.get(key) != value:
            raise SystemExit(f"{cache}: expected {key}={value!r}, got {values.get(key)!r}")
    compiler = Path(values.get("CMAKE_C_COMPILER", "")).resolve()
    if compiler != (build / "bin" / "clang").resolve():
        raise SystemExit(f"{cache}: expected freshly built Clang, got {compiler}")
    asm_compiler = Path(values.get("CMAKE_ASM_COMPILER", "")).resolve()
    if asm_compiler != compiler:
        raise SystemExit(f"{cache}: ASM compiler is not the freshly built Clang: {asm_compiler}")
    flags = values.get("CMAKE_C_FLAGS", "")
    for flag in required_flags:
        if flag not in flags:
            raise SystemExit(f"{cache}: required target C flag is missing: {flag}")
    if "-fno-pic" in flags or "-fno-pie" in flags:
        raise SystemExit(f"{cache}: Raster builtins must remain PIC-capable: {flags}")
    print(f"{triple}: target compiler, Generic/static try-compile, empty sysroot, freestanding flags, baremetal, PIC ON")
PY
printf '%s\n' 'Raster compiler-rt target CMake caches: passed effective-option checks' >> "$EVIDENCE_DIR/tests.txt"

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

typedef unsigned __int128 raster_u128;
static_assert(sizeof(raster_u128) == 16, "X86-64 unsigned __int128 must be 128 bits");

raster_u128 raster_udiv(raster_u128 dividend, raster_u128 divisor) {
  return dividend / divisor;
}

raster_u128 raster_umod(raster_u128 dividend, raster_u128 divisor) {
  return dividend % divisor;
}

extern long double __floatundixf(unsigned long long value);

long double raster_float(unsigned long long value) {
  return __floatundixf(value);
}

void _start(void) {
  volatile raster_u128 dividend = ((raster_u128)1 << 100) + 17;
  volatile raster_u128 divisor = 3;
  volatile raster_u128 quotient = raster_udiv(dividend, divisor);
  volatile raster_u128 remainder = raster_umod(dividend, divisor);
  volatile long double converted = raster_float((unsigned long long)dividend);
  (void)quotient;
  (void)remainder;
  (void)converted;
}
EOF
mcxe_object="$EVIDENCE_DIR/raster-mcxe.o"
mlibc_object="$EVIDENCE_DIR/raster-mlibc.o"
run_logged compile-mcxe-probe "$BUILD_DIR/bin/clang" \
  --target=x86_64-unknown-raster-mcxe -std=c23 -O0 -mno-red-zone \
  -Wall -Wextra -Werror -ffreestanding -fno-stack-protector \
  -fno-sanitize=all -fno-lto -nostdlibinc \
  -c "$probe_source" -o "$mcxe_object"
run_logged compile-mlibc-probe "$BUILD_DIR/bin/clang" \
  --target=x86_64-unknown-raster-mlibc -std=c23 -O0 -mno-red-zone \
  -Wall -Wextra -Werror -ffreestanding -fno-stack-protector \
  -fno-sanitize=all -fno-lto -nostdlibinc \
  -c "$probe_source" -o "$mlibc_object"

triples=(x86_64-unknown-raster-mcxe x86_64-unknown-raster-mlibc)
objects=("$mcxe_object" "$mlibc_object")
probe_elfs=("$EVIDENCE_DIR/raster-mcxe-builtins.elf" "$EVIDENCE_DIR/raster-mlibc-builtins.elf")
resource_dir="$("$BUILD_DIR/bin/clang" -print-resource-dir)"
for index in 0 1; do
  triple="${triples[$index]}"
  object="${objects[$index]}"
  linked_elf="${probe_elfs[$index]}"
  target_evidence="$EVIDENCE_DIR/$triple"
  mkdir -p "$target_evidence"

  run_logged "builtin-path-$triple" "$BUILD_DIR/bin/clang" \
    --target="$triple" --rtlib=compiler-rt -print-libgcc-file-name
  archive="$(tail -n 1 "$LOG_DIR/builtin-path-$triple.log")"
  if [[ ! -f "$archive" ]]; then
    echo "Target-queried builtins archive is missing for $triple: $archive" >&2
    exit 1
  fi
  if [[ "$archive" != "$resource_dir/lib/$triple/libclang_rt.builtins.a" ]]; then
    echo "Builtins archive is outside the exact Clang resource target directory: $archive" >&2
    exit 1
  fi
  cp "$archive" "$target_evidence/libclang_rt.builtins.a"

  manifest="$resource_dir/lib/$triple/clang_rt.builtins.sources.txt"
  if [[ ! -f "$manifest" ]]; then
    echo "Compiler-rt did not emit its builtins source manifest for $triple: $manifest" >&2
    exit 1
  fi
  cp "$manifest" "$target_evidence/clang_rt.builtins.sources.txt"
  run_logged "source-manifest-check-$triple" python3 - "$manifest" <<'PY'
from pathlib import Path
import sys

manifest = Path(sys.argv[1])
sources = {item.strip().replace("\\", "/") for item in manifest.read_text().split(";") if item.strip()}
has_generic = any(item == "floatundixf.c" or item.endswith("/floatundixf.c") for item in sources)
has_redzone_assembly = any(
    item == "x86_64/floatundixf.S" or item.endswith("/x86_64/floatundixf.S")
    for item in sources
)
if not has_generic or has_redzone_assembly:
    raise SystemExit(
        f"Raster floatundixf source selection is wrong: generic C={has_generic}, "
        f"red-zone assembly={has_redzone_assembly}"
    )
print("Raster floatundixf uses the generic C source; x86_64 red-zone assembly is excluded")
PY

  run_logged "archive-members-$triple" "$BUILD_DIR/bin/llvm-ar" t "$archive"
  if ! grep -Fq 'floatundixf.c.o' "$LOG_DIR/archive-members-$triple.log" || \
     grep -Fq 'floatundixf.S.o' "$LOG_DIR/archive-members-$triple.log"; then
    echo "Raster builtins archive has unexpected floatundixf members for $triple" >&2
    exit 1
  fi

  run_logged "undefined-input-symbols-$triple" "$BUILD_DIR/bin/llvm-nm" \
    -j --undefined-only "$object"
  run_logged "defined-archive-symbols-$triple" "$BUILD_DIR/bin/llvm-nm" \
    -j --defined-only "$archive"
  for symbol in __udivti3 __umodti3 __floatundixf; do
    if ! grep -Fxq "$symbol" "$LOG_DIR/undefined-input-symbols-$triple.log"; then
      echo "$triple input did not generate the expected external builtin $symbol" >&2
      exit 1
    fi
    if ! grep -Fxq "$symbol" "$LOG_DIR/defined-archive-symbols-$triple.log"; then
      echo "$triple archive does not define the expected builtin $symbol" >&2
      exit 1
    fi
  done
  if ! grep -Fxq '__udivmodti4' "$LOG_DIR/defined-archive-symbols-$triple.log"; then
    echo "$triple archive does not define __udivmodti4" >&2
    exit 1
  fi

  short_name="${triple##*-}"
  run_logged "link-builtin-probe-$short_name" "$BUILD_DIR/bin/clang" \
    --target="$triple" -B "$BUILD_DIR/bin" -mno-red-zone \
    -nostdlib -static -fuse-ld=lld \
    -Wl,-e,_start -Wl,--no-undefined -Wl,--build-id=none \
    "$object" "$archive" -o "$linked_elf"
  run_logged "final-undefined-symbols-$short_name" "$BUILD_DIR/bin/llvm-nm" \
    -j --undefined-only "$linked_elf"
  if [[ -s "$LOG_DIR/final-undefined-symbols-$short_name.log" ]]; then
    echo "$linked_elf still has undefined symbols after linking the explicit target builtins" >&2
    sed -n '1,100p' "$LOG_DIR/final-undefined-symbols-$short_name.log"
    exit 1
  fi
done

python3 - "$mcxe_object" "${probe_elfs[0]}" "$mlibc_object" "${probe_elfs[1]}" > "$EVIDENCE_DIR/elf-probes.txt" <<'PY'
import pathlib
import sys

expected_common = {"EI_CLASS": 2, "EI_DATA": 1, "EI_OSABI": 0,
                   "e_machine": 62}
for index, filename in enumerate(sys.argv[1:]):
    path = pathlib.Path(filename)
    data = path.read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF":
        raise SystemExit(f"{path}: not a valid ELF object")
    order = "little" if data[5] == 1 else "big" if data[5] == 2 else None
    if order != "little":
        raise SystemExit(f"{path}: expected little-endian ELF, observed EI_DATA={data[5]}")
    expected_type = 1 if path.suffix == ".o" else 2
    expected = dict(expected_common, e_type=expected_type)
    actual = {"EI_CLASS": data[4], "EI_DATA": data[5], "EI_OSABI": data[7],
              "e_type": int.from_bytes(data[16:18], order),
              "e_machine": int.from_bytes(data[18:20], order)}
    if actual != expected:
        raise SystemExit(f"{path}: expected {expected}, observed {actual}")
    if expected_type == 2:
        phoff = int.from_bytes(data[32:40], order)
        phentsize = int.from_bytes(data[54:56], order)
        phnum = int.from_bytes(data[56:58], order)
        if phentsize < 56 or phoff + phentsize * phnum > len(data):
            raise SystemExit(f"{path}: invalid ELF64 program header table")
        for n in range(phnum):
            start = phoff + n * phentsize
            p_type = int.from_bytes(data[start:start + 4], order)
            if p_type == 3:  # PT_INTERP
                raise SystemExit(f"{path}: unexpected PT_INTERP")
            if p_type == 2:  # PT_DYNAMIC
                p_offset = int.from_bytes(data[start + 8:start + 16], order)
                p_filesz = int.from_bytes(data[start + 32:start + 40], order)
                if p_offset + p_filesz > len(data):
                    raise SystemExit(f"{path}: invalid PT_DYNAMIC bounds")
                for pos in range(p_offset, p_offset + p_filesz, 16):
                    tag = int.from_bytes(data[pos:pos + 8], order, signed=True)
                    if tag == 1:  # DT_NEEDED
                        raise SystemExit(f"{path}: unexpected DT_NEEDED entry")
    kind = "ET_REL object" if expected_type == 1 else "static ET_EXEC with no PT_INTERP/DT_NEEDED"
    print(f"{path.name}: ELF64, X86-64, OSABI System V ({kind})")
PY
cat "$EVIDENCE_DIR/elf-probes.txt"
printf '%s\n' 'C23 int128 divide/remainder and float conversion probes linked using only each queried target builtins archive: passed' >> "$EVIDENCE_DIR/tests.txt"

run_logged built-clang-version "$BUILD_DIR/bin/clang" --version
cp "$LOG_DIR/built-clang-version.log" "$EVIDENCE_DIR/built-clang-version.txt"
hash_inputs=(
  "$BUILD_DIR/bin/clang"
  "$BUILD_DIR/bin/ld.lld"
  "$BUILD_DIR/bin/llvm-nm"
  "$BUILD_DIR/bin/llvm-ar"
  "$BUILD_DIR/bin/FileCheck"
  "$mcxe_object" "$mlibc_object"
  "${probe_elfs[@]}"
  "$EVIDENCE_DIR/x86_64-unknown-raster-mcxe/libclang_rt.builtins.a"
  "$EVIDENCE_DIR/x86_64-unknown-raster-mlibc/libclang_rt.builtins.a"
)
sha256sum "${hash_inputs[@]}" > "$EVIDENCE_DIR/sha256.txt"
sha256sum "$EVIDENCE_DIR/x86_64-unknown-raster-mcxe/libclang_rt.builtins.a" \
  > "$EVIDENCE_DIR/x86_64-unknown-raster-mcxe/sha256.txt"
sha256sum "$EVIDENCE_DIR/x86_64-unknown-raster-mlibc/libclang_rt.builtins.a" \
  > "$EVIDENCE_DIR/x86_64-unknown-raster-mlibc/sha256.txt"
cat >> "$EVIDENCE_DIR/metadata.txt" <<'EOF'
validation_scope=TargetParser unit tests, selected Clang driver lit tests, effective compiler-rt target cache/source checks, selected C23 builtins and static probe links
native_sdk_app_or_posix_link=not_attempted (Raster SDK startup/runtime inputs are not part of this gate)
whole_archive_abi=not validated beyond the explicitly probed builtins and source-manifest selection
guest_execution=not_attempted
EOF
printf '%s\n' 'runner_storage=disposable container-local RUNNER_TEMP; no shared /mnt/build/llvm host mount is available' >> "$EVIDENCE_DIR/metadata.txt"

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    printf '%s\n' '## Raster dual-target validation' ''
    printf '%s\n' "- Source SHA: $source_sha"
    printf '%s\n' "- Built compiler: $(head -n 1 "$EVIDENCE_DIR/built-clang-version.txt")"
    printf '%s\n' '- Unit and driver regression tests: passed'
    printf '%s\n' '- Builtins probe links: explicit __udivti3, __umodti3, and __floatundixf references resolved from each queried target archive'
    printf '%s\n' '- Both outputs: static ET_EXEC, ELF64 X86-64, System V OSABI, no PT_INTERP, DT_NEEDED, or undefined symbols'
    printf '%s\n' '- Native SDK app/POSIX link and guest execution: not attempted'
    printf '%s\n' '- Whole-archive ABI remains unqualified beyond the focused symbols and selected floatundixf source'
    printf '%s\n' '- Storage: disposable container-local RUNNER_TEMP; this Coop runner has no shared /mnt/build/llvm host mount'
    printf '%s\n' "- Evidence: $EVIDENCE_DIR"
  } >> "$GITHUB_STEP_SUMMARY"
fi
