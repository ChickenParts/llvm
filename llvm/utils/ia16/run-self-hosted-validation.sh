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
  ''|*[!0-9]*) echo "IA16_PARALLELISM must be a positive integer" >&2; exit 2 ;;
esac
test "$PARALLELISM" -gt 0

for tool in cmake ninja python3 c++ qemu-system-i386 nasm dosbox zstd; do
  command -v "$tool" >/dev/null
 done

rm -rf "$BUILD_DIR" "$RT_BUILD_DIR" "$MATRIX_OUT"
rm -f \
  ia16-selfhosted-*.log \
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
  clang llc ld.lld llvm-mc llvm-objcopy llvm-objdump llvm-readobj \
  llvm-ar llvm-nm FileCheck not count yaml2obj split-file \
  2>&1 | tee ia16-selfhosted-build.log

tests=(
  llvm/test/Other/ia16-acceptance-harness.test
  llvm/test/CodeGen/X86/ia16
  llvm/test/MC/X86/ia16-relocs.s
  llvm/test/MC/X86/ia16-omf-pcrel-call.s
  llvm/test/MC/X86/ia16-omf-writer.s
  llvm/test/tools/llvm-readobj/ia16-image-formats.test
  llvm/test/tools/llvm-readobj/omf-basic.test
  llvm/test/tools/llvm-objdump/ia16-image-formats.test
  llvm/test/tools/llvm-objdump/omf-inspect.test
  clang/test/CodeGen/X86/ia16-far-call-address-spaces.c
  clang/test/CodeGen/X86/ia16-pascal-stdcall.c
  clang/test/CodeGen/X86/ia16-watcall.c
  clang/test/CodeGen/X86/ia16-target-abi.c
  clang/test/Driver/ia16
  clang/test/Driver/ia16-memory-model.c
  clang/test/Driver/fobject-format-omf.c
  lld/test/ELF/ia16-basic.s
  lld/test/ELF/ia16-elks.s
  lld/test/ELF/ia16-omf.s
  lld/test/ELF/ia16-rom.s
  lld/test/ELF/ia16-format-limits.test
)
test -f lld/test/ELF/ia16-relocations.test && \
  tests+=(lld/test/ELF/ia16-relocations.test)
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
  -DCOMPILER_RT_BAREMETAL_BUILD=ON \
  -DCOMPILER_RT_BUILTINS_ENABLE_PIC=OFF \
  2>&1 | tee ia16-selfhosted-runtime.log
cmake --build "$RT_BUILD_DIR" --parallel "$PARALLELISM" --target builtins \
  2>&1 | tee -a ia16-selfhosted-runtime.log

archive="$(find "$RT_BUILD_DIR" -type f -name '*.a' | sort | head -n1)"
test -n "$archive"
"$BUILD_DIR/bin/llvm-nm" --defined-only "$archive" \
  > ia16-selfhosted-runtime-symbols.txt
for symbol in \
  __ashldi3 __ashrdi3 __lshrdi3 __muldi3 \
  __divsi3 __udivsi3 __modsi3 __umodsi3 \
  __divdi3 __udivdi3 __moddi3 __umoddi3 __ia16_far_memcpy; do
  grep -Eq "[[:space:]]${symbol}$" ia16-selfhosted-runtime-symbols.txt
done

cat > ia16-selfhosted-runtime-smoke.c <<'EOF'
typedef unsigned long u32;
typedef unsigned long long u64;
u32 div32(u32 a, u32 b) { return a / b + a % b; }
u64 div64(u64 a, u64 b) { return a / b + a % b + a * b; }
EOF
"$BUILD_DIR/bin/clang" -target ia16-none-elf -mcpu=8086 \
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
    -target ia16-none-elf -mcpu=8086 -mmemory-model="$model" \
    -O1 -S clang/test/CodeGen/X86/ia16-far-call-address-spaces.c \
    -o "ia16-far-call-${model}.s"
  "$BUILD_DIR/bin/llvm-mc" \
    -triple ia16-none-elf -mcpu=8086 -filetype=obj \
    "ia16-far-call-${model}.s" -o "ia16-far-call-${model}.o"
  "$BUILD_DIR/bin/llvm-objdump" -dr "ia16-far-call-${model}.o" \
    > "ia16-far-call-${model}.objdump"
  "$BUILD_DIR/bin/llvm-readobj" --relocations "ia16-far-call-${model}.o" \
    > "ia16-far-call-${model}.readobj"
  grep -Eq 'lcall|call[[:space:]]+far' "ia16-far-call-${model}.objdump"
  grep -Eq 'lcall.*\(%bp\)|call[[:space:]]+far.*\(%bp\)' \
    "ia16-far-call-${model}.objdump"
  grep -Eq 'R_386_16[[:space:]]+far_external([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
  grep -Eq 'R_386_SUB16[[:space:]]+far_external!([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
  grep -Eq 'R_386_SEG16[[:space:]]+far_external!([[:space:]]|$)' \
    "ia16-far-call-${model}.readobj"
done

IA16_MATRIX_OUT="$MATRIX_OUT" \
  bash ia16-tests/run-matrix.sh "$BUILD_DIR/bin" \
  2>&1 | tee ia16-selfhosted-matrix.log
(
  cd "$(dirname "$MATRIX_OUT")"
  tar -czf "$ROOT/ia16-matrix-results.tar.gz" "$(basename "$MATRIX_OUT")"
)
sha256sum ia16-matrix-results.tar.gz \
  > ia16-matrix-results.tar.gz.sha256
