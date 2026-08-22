#!/usr/bin/env bash
set -euo pipefail

# Reproducible hosted IA-16 LLVM/Clang snapshot for the 386 workstation OS.
# The source commit and this recipe are authoritative; the archive is a cache.

ROOT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
BUILD_DIR=${BUILD_DIR:-"${ROOT_DIR}/build-ia16-artifact"}
OUTPUT_DIR=${OUTPUT_DIR:-"${ROOT_DIR}/out-ia16-artifact"}
JOBS=${JOBS:-2}
HOST_ID=${HOST_ID:-linux-x86_64}
SOURCE_SHA=$(git -C "${ROOT_DIR}" rev-parse HEAD)
SOURCE_SHORT_SHA=${SOURCE_SHA:0:12}
TOOLCHAIN_ID="ia16-llvm-${HOST_ID}-${SOURCE_SHORT_SHA}"
STAGE_DIR="${OUTPUT_DIR}/${TOOLCHAIN_ID}"
ARCHIVE_PATH="${OUTPUT_DIR}/${TOOLCHAIN_ID}.tar.xz"
SMOKE_DIR="${OUTPUT_DIR}/smoke-${SOURCE_SHORT_SHA}"

cmake -S "${ROOT_DIR}/llvm" -B "${BUILD_DIR}" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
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
    clang lld llvm-ar llvm-ranlib llvm-nm llvm-size llvm-strip \
    llvm-objcopy llvm-objdump llvm-readobj llvm-readelf llvm-mc

rm -rf "${STAGE_DIR}" "${SMOKE_DIR}"
mkdir -p "${STAGE_DIR}/bin" "${STAGE_DIR}/lib/clang" \
    "${STAGE_DIR}/share/licenses" "${SMOKE_DIR}"

copy_tool() {
    local tool=$1
    if [[ ! -e "${BUILD_DIR}/bin/${tool}" ]]; then
        printf 'required tool was not built: %s\n' "${tool}" >&2
        exit 1
    fi
    cp -L "${BUILD_DIR}/bin/${tool}" "${STAGE_DIR}/bin/${tool}"
}

for tool in clang ld.lld lld llvm-ar llvm-ranlib llvm-nm llvm-size llvm-strip \
            llvm-objcopy llvm-objdump llvm-readobj llvm-readelf llvm-mc; do
    copy_tool "${tool}"
done

RESOURCE_DIR=$("${BUILD_DIR}/bin/clang" -print-resource-dir)
RESOURCE_VERSION=$(basename "${RESOURCE_DIR}")
cp -a "${RESOURCE_DIR}" "${STAGE_DIR}/lib/clang/${RESOURCE_VERSION}"
cp "${ROOT_DIR}/llvm/LICENSE.TXT" "${STAGE_DIR}/share/licenses/LLVM-LICENSE.TXT"
cp "${ROOT_DIR}/clang/LICENSE.TXT" "${STAGE_DIR}/share/licenses/CLANG-LICENSE.TXT"
cp "${ROOT_DIR}/lld/LICENSE.TXT" "${STAGE_DIR}/share/licenses/LLD-LICENSE.TXT"

cat >"${SMOKE_DIR}/ia16-smoke.c" <<'EOF'
typedef unsigned short u16;

u16 w386_ia16_smoke(u16 value)
{
    volatile u16 local = (u16)(value ^ 0x0386u);
    volatile u16 *address = &local;
    return (u16)((*address << 1u) | (*address >> 15u));
}
EOF

COMMON_FLAGS=(
    -march=8086
    -mmemory-model=small
    -std=gnu2x
    -ffreestanding
    -fno-builtin
    -fno-optimize-sibling-calls
    -Oz
)

"${STAGE_DIR}/bin/clang" --target=ia16-pc-none-elf "${COMMON_FLAGS[@]}" \
    -c "${SMOKE_DIR}/ia16-smoke.c" -o "${SMOKE_DIR}/none-elf.o"
"${STAGE_DIR}/bin/clang" --target=ia16-pc-msdos "${COMMON_FLAGS[@]}" \
    -c "${SMOKE_DIR}/ia16-smoke.c" -o "${SMOKE_DIR}/msdos.o"
"${STAGE_DIR}/bin/llvm-readobj" --file-headers \
    "${SMOKE_DIR}/none-elf.o" "${SMOKE_DIR}/msdos.o" \
    >"${SMOKE_DIR}/readobj.txt"
"${STAGE_DIR}/bin/llvm-objdump" -dr \
    "${SMOKE_DIR}/none-elf.o" "${SMOKE_DIR}/msdos.o" \
    >"${SMOKE_DIR}/objdump.txt"
"${STAGE_DIR}/bin/clang" --version >"${SMOKE_DIR}/clang-version.txt"
"${STAGE_DIR}/bin/ld.lld" --version >"${SMOKE_DIR}/lld-version.txt"

cat >"${STAGE_DIR}/README.txt" <<EOF
IA-16 LLVM/Clang convenience snapshot for Workstation386

Source repository: ChickenParts/llvm
Source commit:     ${SOURCE_SHA}
Host:              ${HOST_ID}

Supported acceptance triples:
  ia16-pc-none-elf
  ia16-pc-msdos

The source commit and utils/workstation386/build-ia16-toolchain-artifact-v2.sh
are authoritative. This archive is a convenience cache for the IA-16 BIOS
loader, VM86 firmware agents, DOS bridges, and protected USE16 code.
EOF

python3 - "${STAGE_DIR}" "${SOURCE_SHA}" "${HOST_ID}" "${RESOURCE_VERSION}" <<'PY'
import json
import pathlib
import subprocess
import sys

stage = pathlib.Path(sys.argv[1])
clang = stage / "bin" / "clang"
manifest = {
    "schema_version": 1,
    "toolchain": "ia16-llvm",
    "source_repository": "ChickenParts/llvm",
    "source_commit": sys.argv[2],
    "host": sys.argv[3],
    "clang_resource_version": sys.argv[4],
    "clang_version": subprocess.check_output([str(clang), "--version"], text=True).splitlines()[0],
    "accepted_targets": ["ia16-pc-none-elf", "ia16-pc-msdos"],
    "accepted_memory_model": "small",
    "intended_consumers": [
        "IA-16 BIOS second-stage loader",
        "VM86 firmware agents",
        "DOS packet-driver and redirector bridges",
        "protected USE16 applications and thunks",
    ],
}
(stage / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY

cp -a "${SMOKE_DIR}" "${STAGE_DIR}/share/smoke"

# Generate checksums without attempting to checksum the checksum file itself.
(
    cd "${STAGE_DIR}"
    find . -type f ! -name SHA256SUMS -print0 | sort -z \
        | xargs -0 sha256sum >SHA256SUMS.tmp
    mv SHA256SUMS.tmp SHA256SUMS
)

rm -f "${ARCHIVE_PATH}" "${ARCHIVE_PATH}.sha256"
tar --sort=name --mtime='UTC 1970-01-01' --owner=0 --group=0 --numeric-owner \
    -C "${OUTPUT_DIR}" -cJf "${ARCHIVE_PATH}" "${TOOLCHAIN_ID}"
sha256sum "${ARCHIVE_PATH}" >"${ARCHIVE_PATH}.sha256"
printf '%s\n' "${ARCHIVE_PATH}"
