#!/usr/bin/env bash
# Build Clang with assertions and run every scalar_storage_order regression.
set -euo pipefail

usage() {
  cat <<'EOF'
usage: bash clang/utils/scalar-storage-order/run-tests.sh [build-directory]

The default build directory is build-scalar-storage-order at the repository
root. Set CMAKE_GENERATOR or CMAKE_BUILD_TYPE in the environment to override
the defaults. Existing configured build directories are reconfigured with the
feature's required assertions, projects, tests, and target backends.
EOF
}

if [[ ${1:-} == --help || ${1:-} == -h ]]; then
  usage
  exit 0
fi

if repo_root=$(git rev-parse --show-toplevel 2>/dev/null); then
  :
else
  repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
fi
build_dir=${1:-"$repo_root/build-scalar-storage-order"}
generator=${CMAKE_GENERATOR:-Ninja}
build_type=${CMAKE_BUILD_TYPE:-Release}

cmake_args=(
  -S "$repo_root/llvm"
  -B "$build_dir"
  -DCMAKE_BUILD_TYPE="$build_type"
  -DLLVM_ENABLE_ASSERTIONS=ON
  -DLLVM_ENABLE_PROJECTS=clang
  '-DLLVM_TARGETS_TO_BUILD=X86;PowerPC;ARM'
  -DLLVM_INCLUDE_TESTS=ON
)
if [[ ! -f "$build_dir/CMakeCache.txt" ]]; then
  cmake_args+=(-G "$generator")
fi

# Always reconfigure. Reusing an arbitrary cache without enforcing these values
# can silently omit ARM, assertions, or the Clang test site while still finding
# stale binaries from an older build.
cmake "${cmake_args[@]}"

# Build every executable referenced by the focused tests. A stale build tree
# must not make validation appear green merely because FileCheck, split-file,
# or not happened to exist from an earlier check-all build.
cmake --build "$build_dir" --target \
  clang FileCheck llvm-dwarfdump split-file not

lit="$build_dir/bin/llvm-lit"
test_site="$build_dir/tools/clang/test"
lit_log="$build_dir/scalar-storage-order-lit.log"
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
set +e
"$lit" -sv --show-unsupported \
  --filter='(scalar[-_]storage[-_]order|fsso-struct)' \
  "$test_site" 2>&1 | tee "$lit_log"
lit_status=${PIPESTATUS[0]}
set -e
if (( lit_status != 0 )); then
  exit "$lit_status"
fi

# Unsupported tests are blockers for this focused suite rather than a passing
# result: all required targets and tools are built above. Also reject an empty
# filter result so a rename cannot accidentally produce a false green run.
if grep -Eq 'Unsupported Tests *\([1-9][0-9]*\):' "$lit_log"; then
  echo "error: scalar_storage_order suite contains unsupported tests" >&2
  exit 1
fi
if ! grep -Eq 'Total Discovered Tests: *[1-9][0-9]*' "$lit_log"; then
  echo "error: scalar_storage_order test filter discovered no tests" >&2
  exit 1
fi

if git -C "$repo_root" rev-parse --git-dir >/dev/null 2>&1; then
  git -C "$repo_root" diff --check
  revision=$(git -C "$repo_root" rev-parse HEAD)
elif [[ -f "$repo_root/SCALAR_STORAGE_ORDER_HEAD" ]]; then
  revision=$(cat "$repo_root/SCALAR_STORAGE_ORDER_HEAD")
else
  revision=unversioned-source-export
fi
printf 'scalar_storage_order validation passed at %s\n' "$revision"
