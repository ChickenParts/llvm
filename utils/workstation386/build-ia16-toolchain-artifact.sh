#!/usr/bin/env bash
set -euo pipefail

# Build and package the smallest useful hosted LLVM/Clang toolchain for the
# Workstation386 IA-16 loader, VM86 agents, DOS bridges, and native USE16 code.
#
# The source commit and this recipe are authoritative.  The archive is a
# convenience cache and is always accompanied by a manifest and checksums.

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
BUILD_DIR=${BUILD_DIR:-"${ROOT_DIR}/build-ia16-artifact"}
OUTPUT_DIR=${OUTPUT_DIR:-"${ROOT_DIR}/out-ia16-artifact"}
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)}
SOURCE_SHA=$(git -C "${ROOT_DIR}" rev-parse HEAD)
SOURCE_SHORT_SHA=${SOURCE_SHA:0:12}
HOST_TRIPLE=${HOST_TRIPLE:-linux-x86_64}
TOOLCHAIN_ID="ia16-llvm-${HOST_TRIPLE}-${SOURCE_SHORT_SHA}"
STAGE_DIR="${OUTPUT_DIR}/${TOOLCHAIN_ID}"
ARCHIVE_PATH="${OUTPUT_DIR}/${TOOLCHAIN_ID}.tar.xz"

cmake -S "${ROOT_DIR}/llvm" -B "${BUILD_DIR}" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/opt/ia16-llvm \
    -DLLVM_ENABLE_PROJECTS='clang;lld' \
    -DLLVM_TARGETS_TO_BUILD=X86 \
    -DLLVM_ENABLE_ASSERTIONS=ON \
    -DLLVM_ENABLE_TERMINFO=OFF \
    -DLLVM_ENABLE_ZLIB=OFF \
    -DLLVM_ENABLE_ZSTD=OFF \
    -DLLVM_ENABLE_LIBXML2=OFF \
    -DLLVM_ENABLE_CURL=OFF \
    -DLLVM_ENABLE_HTTPLIB=OFF \
    -DLLVM_ENABLE_BINDINGS=OFF \
    -DLLVM_INCLUDE_TESTS=OFF \
    -DLLVM_INCLUDE_EXAMPLES=OFF \
    -DLLVM_INCLUDE_BENCHMARKS=OFF \
    -DCLANG_INCLUDE_TESTS=OFF \
    -DLLD_INCLUDE_TESTS=OFF

cmake --build "${BUILD_DIR}" --parallel "${JOBS}" --target \
    clang lld llc opt llvm-ar llvm-ranlib llvm-nm llvm-size llvm-strip \
    llvm-objcopy llvm-objdump llvm-readobj llvm-readelf llvm-mc

rm -rf "${STAGE_DIR}"
mkdir -p "${STAGE_DIR}/bin" "${STAGE_DIR}/lib" "${STAGE_DIR}/share/licenses"

copy_tool() {
    local tool=$1
    if [[ ! -e "${BUILD_DIR}/bin/${tool}" ]]; then
        echo "required tool was not built: ${tool}" >&2
        exit 1
    fi
    cp -a "${BUILD_DIR}/bin/${tool}" "${STAGE_DIR}/bin/${tool}"
}

for tool in \
    clang clang++ clang-cpp ld.lld lld lld-link \
    llc opt llvm-ar llvm-ranlib llvm-nm llvm-size llvm-strip \
    llvm-objcopy llvm-objdump llvm-readobj llvm-readelf llvm-mc; do
    copy_tool "${tool}"
done

RESOURCE_DIR=$("${BUILD_DIR}/bin/clang" -print-resource-dir)
RESOURCE_VERSION=$(basename "${RESOURCE_DIR}")
mkdir -p "${STAGE_DIR}/lib/clang"
cp -a "${RESOURCE_DIR}" "${STAGE_DIR}/lib/clang/${RESOURCE_VERSION}"

cp "${ROOT_DIR}/llvm/LICENSE.TXT" "${STAGE_DIR}/share/licenses/LLVM-LICENSE.TXT"
cp "${ROOT_DIR}/clang/LICENSE.TXT" "${STAGE_DIR}/share/licenses/CLANG-LICENSE.TXT"
cp "${ROOT_DIR}/lld/LICENSE.TXT" "${STAGE_DIR}/share/licenses/LLD-LICENSE.TXT"

cat >"${STAGE_DIR}/README.txt" <<EOF
IA-16 LLVM/Clang toolchain convenience snapshot

Source repository: ChickenParts/llvm
Source commit:     ${SOURCE_SHA}
Host:              ${HOST_TRIPLE}

The source commit and build recipe are authoritative.  Use clang with one of
these target triples as appropriate:

  --target=ia16-pc-none-elf
  --target=ia16-pc-msdos

Typical freestanding compile flags:

  -march=8086 -mmemory-model=small -ffreestanding -fno-builtin -Oz

This snapshot is intended for the Workstation386 bootstrap loader, firmware
and VM86 agents, DOS bridges, protected USE16 programs, and ABI tests.
EOF

SMOKE_DIR="${OUTPUT_DIR}/smoke-${SOURCE_SHORT_SHA}"
rm -rf "${SMOKE_DIR}"
mkdir -p "${SMOKE_DIR}"
cat >"${SMOKE_DIR}/smoke.c" <<'EOF'
typedef unsigned short u16;

u16 ia16_smoke_add(u16 left, u16 right)
{
    return (u16)(left + right);
}
EOF

"${STAGE_DIR}/bin/clang" \
    --target=ia16-pc-none-elf \
    -march=8086 \
    -mmemory-model=small \
    -ffreestanding \
    -fno-builtin \
    -fno-optimize-sibling-calls \
    -Oz \
    -c "${SMOKE_DIR}/smoke.c" \
    -o "${SMOKE_DIR}/smoke-elf.o"

"${STAGE_DIR}/bin/clang" \
    --target=ia16-pc-msdos \
    -march=8086 \
    -mmemory-model=small \
    -ffreestanding \
    -fno-builtin \
    -fno-optimize-sibling-calls \
    -Oz \
    -S "${SMOKE_DIR}/smoke.c" \
    -o "${SMOKE_DIR}/smoke-msdos.s"

"${STAGE_DIR}/bin/llvm-readobj" --file-headers "${SMOKE_DIR}/smoke-elf.o" \
    >"${SMOKE_DIR}/smoke-elf.readobj.txt"
"${STAGE_DIR}/bin/clang" --version >"${SMOKE_DIR}/clang-version.txt"

python3 - "${STAGE_DIR}" "${SOURCE_SHA}" "${HOST_TRIPLE}" "${RESOURCE_VERSION}" <<'PY'
import json
import pathlib
import subprocess
import sys

stage = pathlib.Path(sys.argv[1])
source_sha = sys.argv[2]
host = sys.argv[3]
resource_version = sys.argv[4]
clang = stage / "bin" / "clang"
manifest = {
    "schema": 1,
    "toolchain": "ia16-llvm",
    "source_repository": "ChickenParts/llvm",
    "source_commit": source_sha,
    "host": host,
    "resource_version": resource_version,
    "clang_version": subprocess.check_output([str(clang), "--version"], text=True).splitlines()[0],
    "smoke_tested_targets": ["ia16-pc-none-elf", "ia16-pc-msdos"],
    "intended_consumers": [
        "Workstation386 IA-16 loader",
        "VM86 firmware agents",
        "DOS packet-driver bridges",
        "native protected USE16 code",
    ],
}
(stage / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY

(
    cd "${STAGE_DIR}"
    find . -type f -print0 | sort -z | xargs -0 sha256sum >SHA256SUMS
)

rm -f "${ARCHIVE_PATH}"
tar --sort=name \
    --mtime='UTC 1970-01-01' \
    --owner=0 --group=0 --numeric-owner \
    -C "${OUTPUT_DIR}" \
    -cJf "${ARCHIVE_PATH}" \
    "${TOOLCHAIN_ID}"

sha256sum "${ARCHIVE_PATH}" >"${ARCHIVE_PATH}.sha256"
printf '%s\n' "${ARCHIVE_PATH}"
