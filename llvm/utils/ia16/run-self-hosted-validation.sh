#!/usr/bin/env bash
# Run the trusted IA-16 release-facing validation slice locally or from the
# dispatch-only self-hosted GitHub Actions workflow.
set -euo pipefail

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"

BUILD_DIR="${IA16_BUILD_DIR:-$ROOT/build-ia16-selfhosted}"
RT_BUILD_DIR="${IA16_RUNTIME_BUILD_DIR:-$ROOT/build-rt}"
MATRIX_OUT="${IA16_MATRIX_OUT:-$ROOT/ia16-matrix-results}"
PARALLELISM="${IA16_PARALLELISM:-4}"

case "$PARALLELISM" in
  ''|*[!0-9]*)
    printf 'IA16_PARALLELISM must be a positive integer\n' >&2
    exit 2
    ;;
esac
test "$PARALLELISM" -gt 0

for tool in \
  cmake ninja python3 c++ git cat find grep rm sort tar sha256sum tee \
  realpath dirname basename; do
  command -v "$tool" >/dev/null
done

canonical_path() {
  local path=$1
  test -n "$path"
  realpath -m -- "$path"
}

BUILD_DIR="$(canonical_path "$BUILD_DIR")"
RT_BUILD_DIR="$(canonical_path "$RT_BUILD_DIR")"
MATRIX_OUT="$(canonical_path "$MATRIX_OUT")"
for path in "$BUILD_DIR" "$RT_BUILD_DIR" "$MATRIX_OUT"; do
  if [[ "$path" == / || "$path" == "$ROOT" ]]; then
    printf 'refusing unsafe output path: %s\n' "$path" >&2
    exit 2
  fi
  if [[ -e "$path" || -L "$path" ]]; then
    printf 'output path already exists; remove it before running: %s\n' \
      "$path" >&2
    exit 2
  fi
done
if [[ "$BUILD_DIR" == "$RT_BUILD_DIR" || "$BUILD_DIR" == "$MATRIX_OUT" || \
  "$RT_BUILD_DIR" == "$MATRIX_OUT" ]]; then
  printf 'build, runtime, and matrix output paths must be distinct\n' >&2
  exit 2
fi

rm -f -- \
  ia16-selfhosted-*.log \
  ia16-selfhosted-runtime-members.txt \
  ia16-selfhosted-runtime-symbols.txt \
  ia16-selfhosted-runtime-undefined.txt \
  ia16-selfhosted-runtime-smoke.c \
  ia16-selfhosted-runtime-smoke.o \
  ia16-selfhosted-runtime-linked.o \
  ia16-far-call-*.s \
  ia16-far-call-*.o \
  ia16-far-call-*.objdump \
  ia16-far-call-*.readobj \
  ia16-matrix-results.tar.gz \
  ia16-matrix-results.tar.gz.sha256

cmake -S llvm -B "$BUILD_DIR" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DLLVM_ENABLE_ASSERTIONS=ON \
  -DLLVM_ENABLE_PROJECTS='clang;lld' \
  -DLLVM_TARGETS_TO_BUILD=X86 \
  -DLLVM_INCLUDE_TESTS=ON \
  -DLLVM_ENABLE_TERMINFO=OFF \
  -DLLVM_ENABLE_ZLIB=OFF \
  -DLLVM_ENABLE_ZSTD=OFF \
  -DLLVM_ENABLE_LIBXML2=OFF \
  -DLLVM_ENABLE_CURL=OFF \
  -DLLVM_ENABLE_HTTPLIB=OFF \
  -DLLVM_ENABLE_BINDINGS=OFF \
  2>&1 | tee ia16-selfhosted-configure.log

cmake --build "$BUILD_DIR" --parallel "$PARALLELISM" --target \
  clang llc lld llvm-mc llvm-objcopy llvm-objdump llvm-readobj \
  llvm-readelf llvm-ar llvm-ranlib llvm-nm llvm-config llvm-as llvm-dis \
  llvm-lto llvm-lto2 \
  llvm-profdata opt FileCheck not count yaml2obj split-file \
  2>&1 | tee ia16-selfhosted-build.log

shopt -s nullglob
tests=(
  llvm/test/Other/ia16-acceptance-harness.test
  llvm/test/Bitcode/ia16*
  llvm/test/CodeGen/X86/ia16*
  llvm/test/MC/X86/ia16-*.s
  llvm/test/Verifier/ia16*
  llvm/test/tools/llvm-readobj/ia16*.test
  llvm/test/tools/llvm-readobj/omf*.test
  llvm/test/tools/llvm-nm/X86/ia16*.s
  llvm/test/tools/llvm-objdump/ia16*.test
  llvm/test/tools/llvm-objdump/omf*.test
  clang/test/AST/ia16*
  clang/test/CodeGen/X86/ia16-*.c
  clang/test/CodeGen/ia16*.c
  clang/test/CodeGenCXX/ia16*.cpp
  clang/test/Driver/ia16
  clang/test/Driver/ia16-*.c
  clang/test/Driver/fobject-format-omf.c
  clang/test/Frontend/ia16*.c
  clang/test/Preprocessor/init-ia16*.c
  clang/test/Sema/ia16*.c
  lld/test/ELF/ia16*
  lld/test/ELF/lto/ia16*.ll
)
shopt -u nullglob
"$BUILD_DIR/bin/llvm-lit" -sv "${tests[@]}" \
  2>&1 | tee ia16-selfhosted-lit.log

cmake -S compiler-rt -B "$RT_BUILD_DIR" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$BUILD_DIR/bin/clang" \
  -DCMAKE_ASM_COMPILER="$BUILD_DIR/bin/clang" \
  -DCMAKE_C_COMPILER_TARGET=ia16-none-elf \
  -DCMAKE_ASM_COMPILER_TARGET=ia16-none-elf \
  -DCMAKE_SYSTEM_NAME=Generic \
  -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
  -DLLVM_CMAKE_DIR="$ROOT/llvm/cmake/modules" \
  -DCOMPILER_RT_BUILD_BUILTINS=ON \
  -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
  -DCOMPILER_RT_BUILD_XRAY=OFF \
  -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
  -DCOMPILER_RT_BUILD_PROFILE=OFF \
  -DCOMPILER_RT_INCLUDE_TESTS=OFF \
  -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON \
  -DCOMPILER_RT_DEFAULT_TARGET_ARCH=ia16 \
  -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF \
  -DCOMPILER_RT_BAREMETAL_BUILD=ON \
  -DCOMPILER_RT_BUILTINS_ENABLE_PIC=OFF \
  2>&1 | tee ia16-selfhosted-runtime.log
cmake --build "$RT_BUILD_DIR" --parallel "$PARALLELISM" --target builtins \
  2>&1 | tee -a ia16-selfhosted-runtime.log

mapfile -t archives < <(
  find "$RT_BUILD_DIR" -type f -name 'libclang_rt.builtins-ia16.a' -print | sort
)
if (( ${#archives[@]} != 1 )); then
  printf 'expected one IA-16 builtins archive, found %s\n' \
    "${#archives[@]}" >&2
  exit 1
fi
archive=${archives[0]}
printf 'builtins_archive=%s\n' "$archive" | tee -a ia16-selfhosted-runtime.log
"$BUILD_DIR/bin/llvm-ar" t "$archive" > ia16-selfhosted-runtime-members.txt
test -s ia16-selfhosted-runtime-members.txt
"$BUILD_DIR/bin/llvm-nm" --defined-only "$archive" \
  > ia16-selfhosted-runtime-symbols.txt
for symbol in \
  __ashldi3 __ashlsi3 __ashrdi3 __ashrsi3 __lshrdi3 __lshrsi3 \
  __muldi3 __mulsi3 __divdi3 __divsi3 __udivdi3 __udivsi3 \
  __moddi3 __modsi3 __umoddi3 __umodsi3 __ia16_far_memcpy; do
  grep -Eq "[[:space:]]${symbol}$" ia16-selfhosted-runtime-symbols.txt
done

cat > ia16-selfhosted-runtime-smoke.c <<'EOF'
typedef unsigned long u32;
typedef unsigned long long u64;
u32 div32(u32 a, u32 b) { return a / b + a % b; }
u64 div64(u64 a, u64 b) { return a / b + a % b + a * b; }
EOF
"$BUILD_DIR/bin/clang" --target=ia16-none-elf -march=8086 \
  -ffreestanding -fno-stack-protector -O1 -c \
  ia16-selfhosted-runtime-smoke.c -o ia16-selfhosted-runtime-smoke.o
"$BUILD_DIR/bin/ld.lld" -m elf_ia16 -r \
  ia16-selfhosted-runtime-smoke.o "$archive" \
  -o ia16-selfhosted-runtime-linked.o
"$BUILD_DIR/bin/llvm-nm" --undefined-only ia16-selfhosted-runtime-linked.o \
  > ia16-selfhosted-runtime-undefined.txt
! grep -E '__((u)?div|((u)?mod)|mul)(si|di)3' \
  ia16-selfhosted-runtime-undefined.txt

for model in small medium compact large; do
  "$BUILD_DIR/bin/clang" \
    --target=ia16-none-elf -march=8086 -mmemory-model="$model" \
    -O1 -S clang/test/CodeGen/X86/ia16-far-call-address-spaces.c \
    -o "ia16-far-call-${model}.s"
  "$BUILD_DIR/bin/llvm-mc" \
    -triple=ia16-none-elf -mcpu=8086 -filetype=obj \
    "ia16-far-call-${model}.s" -o "ia16-far-call-${model}.o"
  "$BUILD_DIR/bin/llvm-objdump" -dr --triple=ia16 --mcpu=8086 \
    "ia16-far-call-${model}.o" > "ia16-far-call-${model}.objdump"
  "$BUILD_DIR/bin/llvm-readobj" --relocations \
    "ia16-far-call-${model}.o" > "ia16-far-call-${model}.readobj"
  grep -Eq 'lcall|call[[:space:]]+far' \
    "ia16-far-call-${model}.objdump"
  grep -Eq 'lcall.*\(%bp\)|call[[:space:]]+far.*\(%bp\)' \
    "ia16-far-call-${model}.objdump"
  grep -Eq 'R_386_16[[:space:]]+far_external([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
  grep -Eq 'R_386_SUB16[[:space:]]+far_external!([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
  grep -Eq 'R_386_SEG16[[:space:]]+far_external!([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
done

(
  unset \
    IA16_MATRIX_SOURCE IA16_MATRIX_CPUS IA16_MATRIX_MODELS \
    IA16_MATRIX_OPT_LEVELS IA16_MATRIX_DEBUG_LEVELS \
    IA16_MATRIX_FORMATS IA16_MATRIX_FLOAT_MODES \
    IA16_MATRIX_CELL_TIMEOUT
  export IA16_MATRIX_ALLOW_EXISTING=0
  export IA16_MATRIX_KEEP_OBJECTS=1
  export IA16_MATRIX_OUT="$MATRIX_OUT"
  bash ia16-tests/run-matrix.sh "$BUILD_DIR/bin"
) 2>&1 | tee ia16-selfhosted-matrix.log

python3 - "$MATRIX_OUT/summary.json" "$MATRIX_OUT/provenance.json" <<'PY'
import json
import sys

summary_path, provenance_path = sys.argv[1:]
with open(summary_path, encoding="utf-8") as stream:
    summary = json.load(stream)
with open(provenance_path, encoding="utf-8") as stream:
    provenance = json.load(stream)

expected_dimensions = {
    "cpus": ["8086", "80186", "80286", "80386", "80486"],
    "models": ["tiny", "small", "medium", "compact", "large"],
    "optimizations": ["-O0", "-O1", "-O2", "-O3", "-Os", "-Oz"],
    "debug_levels": ["none", "line", "full"],
    "formats": ["elf", "omf"],
    "float_modes": ["default", "soft"],
}
expected_summary = {"total": 1800, "passed": 1800, "failed": 0}
errors = [
    f"summary {key}={summary.get(key)!r}, expected {value!r}"
    for key, value in expected_summary.items()
    if summary.get(key) != value
]
if provenance.get("cell_count") != 1800:
    errors.append(f"provenance cell_count={provenance.get('cell_count')!r}")
if provenance.get("dimensions") != expected_dimensions:
    errors.append("provenance dimensions do not match the release matrix")
if provenance.get("discard_objects") is not False:
    errors.append("matrix object evidence was discarded")
if errors:
    raise SystemExit("; ".join(errors))
PY

MATRIX_PARENT="$(dirname -- "$MATRIX_OUT")"
MATRIX_NAME="$(basename -- "$MATRIX_OUT")"
(
  cd "$MATRIX_PARENT"
  tar -czf "$ROOT/ia16-matrix-results.tar.gz" "$MATRIX_NAME"
)
sha256sum ia16-matrix-results.tar.gz \
  > ia16-matrix-results.tar.gz.sha256
