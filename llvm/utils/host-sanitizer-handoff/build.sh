#!/usr/bin/env bash
# Usage: build.sh PINNED_SOURCE EXISTING_COMPILER_BUILD NEW_HANDOFF_ROOT [JOBS] [EXPECTED_REVISION]
set -euo pipefail
src=$(realpath "$1")
compiler=$(realpath "$2")
out=$(realpath -m "$3")
jobs=${4:-4}
expected_revision=${5:-236a8b484187518da210ed26f7ecabab46fc68db}
actual_revision=$(git -C "$src" rev-parse HEAD)
if [[ "$actual_revision" != "$expected_revision" ]]; then
  echo "Runtime source revision $actual_revision does not match expected $expected_revision" >&2
  exit 1
fi
git -C "$src" diff HEAD --exit-code -- compiler-rt cmake llvm/cmake
if [[ -n "$(git -C "$src" ls-files --others -- compiler-rt cmake llvm/cmake)" ]]; then
  echo 'Runtime/CMake source contains untracked files; use a clean pinned checkout.' >&2
  exit 1
fi
# A published handoff must never be overwritten.
if [[ -e "$out/install/MANIFEST.json" ]]; then
  echo 'Use a new handoff directory; this package is already published.' >&2
  exit 1
fi
mkdir -p "$out/evidence" "$out/install/bin" "$out/install/lib/clang/23"
[[ "$($compiler/bin/clang -dumpversion)" == 23.* ]]
"$compiler/bin/clang" --version > "$out/evidence/compiler-version.txt"
git -C "$src" rev-parse HEAD > "$out/evidence/runtime-revision.txt"
cmake -G Ninja -S "$src/compiler-rt" -B "$out/build" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$compiler/bin/clang" \
  -DCMAKE_CXX_COMPILER="$compiler/bin/clang++" \
  -DCMAKE_C_COMPILER_TARGET=x86_64-unknown-linux-gnu \
  -DCMAKE_CXX_COMPILER_TARGET=x86_64-unknown-linux-gnu \
  -DCMAKE_INSTALL_PREFIX="$out/install/lib/clang/23" \
  -DLLVM_CONFIG_PATH="$compiler/bin/llvm-config" \
  -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON \
  -DCOMPILER_RT_BUILD_SANITIZERS=ON \
  '-DCOMPILER_RT_SANITIZERS_TO_BUILD=asan;ubsan_minimal' \
  -DCOMPILER_RT_BUILD_LIBFUZZER=ON \
  -DCOMPILER_RT_BUILD_XRAY=OFF -DCOMPILER_RT_BUILD_PROFILE=OFF \
  -DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_BUILD_CTX_PROFILE=OFF \
  -DCOMPILER_RT_BUILD_MEMPROF=OFF -DCOMPILER_RT_INCLUDE_TESTS=OFF \
  -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=ON > "$out/evidence/configure.log" 2>&1
ninja -C "$out/build" -j "$jobs" install > "$out/evidence/build.log" 2>&1
cp "$compiler/bin/clang-23" "$out/install/bin/clang-23"
ln -sfn clang-23 "$out/install/bin/clang"
ln -sfn clang-23 "$out/install/bin/clang++"
cp -a "$compiler/lib/clang/23/include/." "$out/install/lib/clang/23/include/"
