#!/usr/bin/env bash
# Build all generic and IA16 compiler-rt builtins, including soft floating point.
set -euo pipefail
source_root="$(cd "$1" && pwd -P)"
tool_root="$(cd "$2" && pwd -P)"
build_root=$3
if [[ -e "$build_root" ]]; then
  echo "Build directory already exists: $build_root" >&2
  exit 1
fi
resource_dir=$("$tool_root/bin/clang" -print-resource-dir)
case "$resource_dir" in
  "$tool_root"/*)
    resource_path=${resource_dir#"$tool_root"/}
    ;;
  *)
    printf 'Clang resource directory is outside TOOL_ROOT: %s\n' \
      "$resource_dir" >&2
    exit 1
    ;;
esac

cmake -S "$source_root/compiler-rt" -B "$build_root" -G Ninja \
  -C "$source_root/compiler-rt/cmake/caches/IA16Builtins.cmake" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_C_COMPILER="$tool_root/bin/clang" \
  -DCMAKE_ASM_COMPILER="$tool_root/bin/clang" \
  -DCMAKE_INSTALL_PREFIX=/ \
  -DCOMPILER_RT_OUTPUT_DIR="$build_root" \
  -DCOMPILER_RT_INSTALL_PATH:PATH="$resource_path" \
  -DLLVM_CMAKE_DIR="$source_root/llvm/cmake/modules"
ninja -C "$build_root" -j "${JOBS:-4}" builtins
