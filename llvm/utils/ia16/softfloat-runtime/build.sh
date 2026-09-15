#!/usr/bin/env bash
# Build all generic and IA16 compiler-rt builtins, including soft floating point.
set -euo pipefail
source_root=$1
tool_root=$2
build_root=$3
if [[ -e "$build_root" ]]; then
  echo "Build directory already exists: $build_root" >&2
  exit 1
fi
cmake -S "$source_root/compiler-rt" -B "$build_root" -G Ninja \
 -DCMAKE_BUILD_TYPE=Release \
 -DCMAKE_C_COMPILER="$tool_root/bin/clang" \
 -DCMAKE_ASM_COMPILER="$tool_root/bin/clang" \
 -DCMAKE_C_COMPILER_TARGET=ia16-none-elf \
 -DCMAKE_ASM_COMPILER_TARGET=ia16-none-elf \
 '-DCMAKE_C_FLAGS=-march=8086 -mmemory-model=small -ffreestanding -fno-stack-protector -fno-pic -fno-pie' \
 '-DCMAKE_ASM_FLAGS=-march=8086 -mmemory-model=small' \
 -DCMAKE_SYSTEM_NAME=Generic -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY \
 -DLLVM_CMAKE_DIR="$source_root/llvm/cmake/modules" \
 -DCOMPILER_RT_BUILD_BUILTINS=ON -DCOMPILER_RT_BUILD_SANITIZERS=OFF \
 -DCOMPILER_RT_BUILD_XRAY=OFF -DCOMPILER_RT_BUILD_LIBFUZZER=OFF \
 -DCOMPILER_RT_BUILD_PROFILE=OFF -DCOMPILER_RT_BUILD_MEMPROF=OFF \
 -DCOMPILER_RT_BUILD_ORC=OFF -DCOMPILER_RT_INCLUDE_TESTS=OFF \
 -DCOMPILER_RT_DEFAULT_TARGET_ONLY=ON -DCOMPILER_RT_DEFAULT_TARGET_ARCH=ia16 \
 -DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF -DCOMPILER_RT_BAREMETAL_BUILD=ON \
 -DCOMPILER_RT_BUILTINS_ENABLE_PIC=OFF
cmake --build "$build_root" --parallel "${JOBS:-4}" --target builtins
