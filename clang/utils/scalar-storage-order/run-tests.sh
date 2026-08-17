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

# Build every executable referenced by the focused tests. A stale build tree
# must not make validation appear green merely because FileCheck, split-file,
# or not happened to exist from an earlier check-all build.
cmake --build "$build_dir" --target \
  clang FileCheck llvm-dwarfdump split-file not

lit="$build_dir/bin/llvm-lit"
test_site="$build_dir/tools/clang/test"
required_tools=(clang FileCheck llvm-dwarfdump split-file not)

if [[ ! -x "$lit" ]]; then
  echo "error: llvm-lit was not generated at $lit" >&2
  exit 1
fi
if [[ ! -f "$test_site/lit.site.cfg.py" ]]; then
  echo "error: Clang lit site configuration is missing at $test_site" >&2
  exit 1
fi
for tool in "${required_tools[@]}"; do
  if [[ ! -x "$build_dir/bin/$tool" ]]; then
    echo "error: required test tool is missing: $build_dir/bin/$tool" >&2
    exit 1
  fi
done

# The build-tree test directory contains lit.site.cfg.py and redirects discovery
# to the source tree; test files are not copied into the build directory. Let lit
# perform that discovery, then retain only this feature's tests by basename.
"$lit" -sv \
  --filter='(scalar-storage-order|fsso-struct)' \
  "$test_site"

git -C "$repo_root" diff --check
printf 'scalar_storage_order validation passed at %s\n' \
  "$(git -C "$repo_root" rev-parse HEAD)"
