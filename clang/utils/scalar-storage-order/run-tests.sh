#!/usr/bin/env bash
# Build Clang with assertions and run every scalar_storage_order regression.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: bash clang/utils/scalar-storage-order/run-tests.sh [build-directory]

The default build directory is build-scalar-storage-order at the repository
root. Set CMAKE_GENERATOR or CMAKE_BUILD_TYPE in the environment to override
the defaults. Existing configured build directories are reused.
EOF
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  usage
  exit 0
fi

repo_root=$(git rev-parse --show-toplevel)
build_dir=${1:-"$repo_root/build-scalar-storage-order"}
generator=${CMAKE_GENERATOR:-Ninja}
build_type=${CMAKE_BUILD_TYPE:-Release}

if [[ ! -f "$build_dir/CMakeCache.txt" ]]; then
  cmake -S "$repo_root/llvm" -B "$build_dir" -G "$generator" \
    -DCMAKE_BUILD_TYPE="$build_type" \
    -DLLVM_ENABLE_ASSERTIONS=ON \
    -DLLVM_ENABLE_PROJECTS=clang \
    -DLLVM_TARGETS_TO_BUILD='X86;PowerPC'
fi

cmake --build "$build_dir" --target \
  clang llvm-dwarfdump llvm-lit

lit="$build_dir/bin/llvm-lit"
if [[ ! -x "$lit" ]]; then
  echo "error: llvm-lit was not generated at $lit" >&2
  exit 1
fi

shopt -s nullglob
cases=(
  "$build_dir/tools/clang/test/AST/"*scalar-storage-order*
  "$build_dir/tools/clang/test/CodeGen/"*scalar-storage-order*
  "$build_dir/tools/clang/test/CodeGenCXX/"*scalar-storage-order*
  "$build_dir/tools/clang/test/Driver/"*sso-struct*
  "$build_dir/tools/clang/test/Modules/"*scalar-storage-order*
  "$build_dir/tools/clang/test/PCH/"*scalar-storage-order*
  "$build_dir/tools/clang/test/Sema/"*scalar-storage-order*
)
shopt -u nullglob

if (( ${#cases[@]} == 0 )); then
  echo "error: no generated scalar_storage_order tests found under $build_dir" >&2
  exit 1
fi

printf 'Running %d scalar_storage_order tests\n' "${#cases[@]}"
"$lit" -sv "${cases[@]}"

git -C "$repo_root" diff --check
printf 'scalar_storage_order validation passed at %s\n' \
  "$(git -C "$repo_root" rev-parse HEAD)"
