#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import hashlib
import pathlib
import tarfile
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[1]
MAC68K = ROOT / "llvm" / "utils" / "mac68k"
PAYLOAD = ROOT / ".github" / "mac68k-hfs-payload.tar.gz"

MACHFS_COMMIT = "4f554286e6f5276a5b4d6d76f64fcecce31f1c26"
MACHFS_FILES = {
    "machfs/__init__.py": "6f83ba4d1413af59f403bc8de7979f8d4855402f",
    "machfs/bitmanip.py": "0d1b90b3d0098efdb48b58e5da3277e0989fbb64",
    "machfs/btree.py": "32d3d3fc382c57cb910cd99737c1013eb31465e2",
    "machfs/directory.py": "842cb2eda56494afe5ee351e863eec10313e0ab4",
    "machfs/main.py": "4faa760c6a29b5526b75ad1c42a79bc7a25a1666",
    "LICENSE": "9ee5349753fb9d5ebf27c7aff42282010a583846",
}


def git_blob_sha(data: bytes) -> str:
    prefix = f"blob {len(data)}\0".encode("ascii")
    return hashlib.sha1(prefix + data).hexdigest()


def replace_once(path: pathlib.Path, old: str, new: str) -> None:
    replace_exact(path, old, new, expected=1)


def replace_exact(
    path: pathlib.Path, old: str, new: str, *, expected: int
) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count != expected:
        raise RuntimeError(
            f"{path}: expected {expected} patch contexts, found {count}: {old!r}"
        )
    path.write_text(text.replace(old, new), encoding="utf-8")


def unpack_payload() -> None:
    with tarfile.open(PAYLOAD, "r:gz") as archive:
        for member in archive.getmembers():
            target = (MAC68K / member.name).resolve()
            if MAC68K.resolve() not in target.parents and target != MAC68K.resolve():
                raise RuntimeError(f"unsafe payload path: {member.name}")
        archive.extractall(MAC68K)


def vendor_machfs() -> None:
    destination = MAC68K / "third_party" / "machfs"
    destination.mkdir(parents=True, exist_ok=True)
    for source, expected_sha in MACHFS_FILES.items():
        url = (
            "https://raw.githubusercontent.com/elliotnunn/machfs/"
            f"{MACHFS_COMMIT}/{source}"
        )
        with urllib.request.urlopen(url, timeout=30) as response:
            data = response.read()
        actual_sha = git_blob_sha(data)
        if actual_sha != expected_sha:
            raise RuntimeError(
                f"machfs {source}: expected blob {expected_sha}, got {actual_sha}"
            )
        output_name = "LICENSE" if source == "LICENSE" else pathlib.Path(source).name
        (destination / output_name).write_bytes(data)


def patch_cmake() -> None:
    path = MAC68K / "CMakeLists.txt"
    replace_once(
        path,
        "  mac68k_binhex.py\n  mac68k_resources.py\n",
        "  mac68k_binhex.py\n  mac68k_dc42.py\n  mac68k_image.py\n  mac68k_resources.py\n",
    )
    replace_once(
        path,
        "  FORMATS.md\n  INSTALL.md\n  README.md\n",
        "  FORMATS.md\n  IMAGES.md\n  INSTALL.md\n  README.md\n",
    )
    replace_once(
        path,
        "  llvm-mac68k-rez\n  llvm-mac68k-verify\n",
        "  llvm-mac68k-rez\n  llvm-mac68k-image\n  llvm-mac68k-verify\n",
    )
    include_install = '''install(\n  DIRECTORY include/\n  DESTINATION "${mac68k_runtime_install_dir}/include"\n  COMPONENT mac68k-toolchain\n  FILES_MATCHING PATTERN "*.h")\n'''
    replace_once(
        path,
        include_install,
        include_install
        + '''\ninstall(\n  DIRECTORY third_party/\n  DESTINATION "${mac68k_runtime_install_dir}/third_party"\n  COMPONENT mac68k-toolchain)\n''',
    )
    rez_launcher = '''set(MAC68K_TOOL_MODULE "mac68k_rez")\nset(MAC68K_TOOL_NAME "llvm-mac68k-rez")\nconfigure_file(\n  mac68k-tool-launcher.py.in\n  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-rez"\n  @ONLY)\n'''
    replace_once(
        path,
        rez_launcher,
        rez_launcher
        + '''\nset(MAC68K_TOOL_MODULE "mac68k_image")\nset(MAC68K_TOOL_NAME "llvm-mac68k-image")\nconfigure_file(\n  mac68k-tool-launcher.py.in\n  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-image"\n  @ONLY)\n''',
    )
    replace_once(
        path,
        '  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-rez"\n  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"\n',
        '  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-rez"\n  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-image"\n  "${CMAKE_CURRENT_BINARY_DIR}/llvm-mac68k-verify"\n',
    )


def patch_installer() -> None:
    path = MAC68K / "install.sh"
    replace_once(
        path,
        'mkdir -p "$runtime_dir/include" "$runtime_dir/tests" "$bin_dir"\n',
        'mkdir -p "$runtime_dir/include" "$runtime_dir/tests" \\\n  "$runtime_dir/third_party/machfs" \\\n  "$runtime_dir/third_party/macresources" "$bin_dir"\n',
    )
    replace_once(
        path,
        "  mac68k_binhex.py \\\n  mac68k_resources.py \\\n",
        "  mac68k_binhex.py \\\n  mac68k_dc42.py \\\n  mac68k_image.py \\\n  mac68k_resources.py \\\n",
    )
    replace_once(
        path,
        "  mac68k-clang \\\n  llvm-mac68k-rez \\\n  llvm-mac68k-segment \\\n  DRIVER.md \\\n  FORMATS.md \\\n  INSTALL.md \\\n",
        "  mac68k-clang \\\n  llvm-mac68k-rez \\\n  llvm-mac68k-image \\\n  llvm-mac68k-segment \\\n  DRIVER.md \\\n  FORMATS.md \\\n  IMAGES.md \\\n  INSTALL.md \\\n",
    )
    header_loop = '''for file in "$script_dir"/include/*.h; do\n  install -m 0644 "$file" "$runtime_dir/include/$(basename "$file")"\ndone\n'''
    replace_once(
        path,
        header_loop,
        header_loop
        + '''\nfor file in "$script_dir"/third_party/machfs/*.py; do\n  install -m 0644 "$file" \\\n    "$runtime_dir/third_party/machfs/$(basename "$file")"\ndone\ninstall -m 0644 "$script_dir/third_party/machfs/LICENSE" \\\n  "$runtime_dir/third_party/machfs/LICENSE"\ninstall -m 0644 "$script_dir/third_party/README.md" \\\n  "$runtime_dir/third_party/README.md"\ninstall -m 0644 "$script_dir/third_party/macresources/__init__.py" \\\n  "$runtime_dir/third_party/macresources/__init__.py"\n''',
    )
    rez_bin = '''cat >"$bin_dir/llvm-mac68k-rez" <<EOF\n#!/bin/sh\nexport PYTHONPATH='$runtime_dir'\\${PYTHONPATH:+:\\$PYTHONPATH}\nexec python3 '$runtime_dir/mac68k_rez.py' "\\$@"\nEOF\nchmod 0755 "$bin_dir/llvm-mac68k-rez"\n'''
    replace_once(
        path,
        rez_bin,
        rez_bin
        + '''\ncat >"$bin_dir/llvm-mac68k-image" <<EOF\n#!/bin/sh\nexport PYTHONPATH='$runtime_dir'\\${PYTHONPATH:+:\\$PYTHONPATH}\nexec python3 '$runtime_dir/mac68k_image.py' "\\$@"\nEOF\nchmod 0755 "$bin_dir/llvm-mac68k-image"\n''',
    )


def patch_tests() -> None:
    path = ROOT / "llvm" / "test" / "tools" / "llvm-mac68k-pack" / "python-unit.test"
    replace_once(
        path,
        "# RUN: %python %S/../../../utils/mac68k/tests/test_binhex.py\n",
        "# RUN: %python %S/../../../utils/mac68k/tests/test_binhex.py\n"
        "# RUN: %python %S/../../../utils/mac68k/tests/test_dc42.py\n"
        "# RUN: %python %S/../../../utils/mac68k/tests/test_image.py\n",
    )


def patch_readme() -> None:
    path = MAC68K / "README.md"
    replace_once(
        path,
        "See [FORMATS.md](FORMATS.md) for the format boundary,\n[RESOURCES.md](RESOURCES.md) for source-controlled application resources, and\n[SEGMENTS.md](SEGMENTS.md) for the near-model multi-`CODE` pipeline.\n",
        "See [FORMATS.md](FORMATS.md) for the format boundary,\n[IMAGES.md](IMAGES.md) for HFS and Disk Copy deployment images,\n[RESOURCES.md](RESOURCES.md) for source-controlled application resources, and\n[SEGMENTS.md](SEGMENTS.md) for the near-model multi-`CODE` pipeline.\n",
    )
    replace_once(
        path,
        "llvm-mac68k-rez\nllvm-mac68k-verify\n",
        "llvm-mac68k-rez\nllvm-mac68k-image\nllvm-mac68k-verify\n",
    )
    marker = "## Objects, archives, and LTO\n"
    deployment = '''## HFS and Disk Copy deployment images\n\nThe deployment-image tool places any packaged application in a deterministic\nHFS Standard volume while preserving its resource fork, Finder creator, and\nFinder flags:\n\n```sh\nllvm-mac68k-image create Hello.hqx \\\n  --size 800k --volume-name "Hello Disk" -o Hello.dsk\nllvm-mac68k-image create Hello.bin \\\n  --size 1440k --format dc42 -o Hello.image\nllvm-mac68k-image verify Hello.image\n```\n\nRaw HFS images can use any aligned size of at least 400K. Disk Copy 4.2 output\nis limited to recognized 400K, 720K, 800K, and 1.44M floppy geometries and is\nread back through independent HFS and checksum verification. These application\nvolumes contain no proprietary System software or ROM material. See\n[IMAGES.md](IMAGES.md) for the complete contract.\n\n'''
    replace_once(path, marker, deployment + marker)
    replace_once(
        path,
        "7. HFS/DC42 deployment images and automated System 6/System 7 launch tests;\n",
        "7. automated System 6/System 7 launch tests and bootable system-image\n   composition;\n",
    )


def patch_formats() -> None:
    path = MAC68K / "FORMATS.md"
    replace_once(
        path,
        "| raw resource fork | one byte stream | implemented | image builders and resource editors |\n",
        "| raw resource fork | one byte stream | implemented | image builders and resource editors |\n"
        "| raw HFS Standard | one disk byte stream | implemented by `llvm-mac68k-image` | emulator and mounted-volume deployment |\n"
        "| Disk Copy 4.2 / DC42 | 84-byte header plus HFS disk bytes | implemented by `llvm-mac68k-image` | vintage disk-image tools and floppy deployment |\n",
    )
    old_section = '''### HFS and disk-image output\n\nPlain HFS volumes and Disk Copy 4.2/DC42 images would simplify emulator and\nreal-media deployment. They should consume the existing resource fork and\nFinder metadata without changing code generation or linking.\n\n'''
    new_section = '''### HFS and disk-image output\n\n`llvm-mac68k-image` consumes any supported packaged application and creates a\ndeterministic HFS Standard volume containing one root-level `APPL` file. Its\nresource fork, creator code, and Finder flags are preserved. The same raw HFS\nbytes can be wrapped in a tagless Disk Copy 4.2 header with validated geometry\nmetadata and rotate-add checksums. This is a deployment layer above the\nresource-fork executable, not a compiler object format.\n\n'''
    replace_once(path, old_section, new_section)
    replace_once(
        path,
        "1. automated System 6/System 7 launch tests and HFS/DC42 deployment tooling;\n",
        "1. automated System 6/System 7 launch tests and bootable system-image\n   composition;\n",
    )


def patch_install() -> None:
    path = MAC68K / "INSTALL.md"
    replace_exact(
        path,
        "llvm-mac68k-rez\nllvm-mac68k-verify\n",
        "llvm-mac68k-rez\nllvm-mac68k-image\nllvm-mac68k-verify\n",
        expected=2,
    )
    replace_once(
        path,
        "- MacBinary II/III, AppleSingle, AppleDouble, and BinHex 4.0 serializers;\n",
        "- MacBinary II/III, AppleSingle, AppleDouble, and BinHex 4.0 serializers;\n"
        "- deterministic HFS Standard and Disk Copy 4.2 deployment-image tools;\n",
    )
    marker = "## Source-tree development\n"
    section = '''## HFS and Disk Copy images\n\nCreate an emulator-ready raw HFS volume or a Disk Copy 4.2 floppy image from\nany packaged application:\n\n```sh\nllvm-mac68k-image create Hello.hqx --size 800k -o Hello.dsk\nllvm-mac68k-image create Hello.bin \\\n  --size 1440k --format dc42 -o Hello.image\nllvm-mac68k-image verify Hello.image\n```\n\nThe HFS implementation and its MIT license are installed with the toolchain; no\nadditional Python package is required. The generated volumes contain the\napplication only and do not include proprietary System software.\n\n'''
    replace_once(path, marker, section + marker)
    replace_once(
        path,
        "The target-specific source and runtime are all installed from this tree. The\nhost-side linker, resource compiler, packer, verifier, and segment tools\n",
        "The target-specific source and runtime are all installed from this tree. The\nhost-side linker, resource compiler, packer, verifier, image builder, and segment tools\n",
    )


def patch_workflow() -> None:
    path = ROOT / ".github" / "workflows" / "mac68k-bootstrap.yml"
    replace_once(
        path,
        '          test -x stage/bin/llvm-mac68k-pack\n          test -x stage/bin/llvm-mac68k-verify\n',
        '          test -x stage/bin/llvm-mac68k-pack\n          test -x stage/bin/llvm-mac68k-image\n          test -x stage/bin/llvm-mac68k-verify\n          test -f "$runtime_dir/third_party/machfs/LICENSE"\n',
    )
    replace_once(
        path,
        '          stage/bin/llvm-mac68k-pack --help >/dev/null\n          stage/bin/llvm-mac68k-verify --help >/dev/null\n',
        '          stage/bin/llvm-mac68k-pack --help >/dev/null\n          stage/bin/llvm-mac68k-image --help >/dev/null\n          stage/bin/llvm-mac68k-verify --help >/dev/null\n',
    )
    marker = "          grep -q 'MacBinary III' mac68k-smoke/staged-verify.log\n"
    replacement = marker + '''\n          stage/bin/llvm-mac68k-image create \\\n            mac68k-smoke/Staged.bin \\\n            --size 800k \\\n            --volume-name 'LLVM Stage' \\\n            --format dc42 \\\n            -o mac68k-smoke/Staged.image\n          stage/bin/llvm-mac68k-image verify mac68k-smoke/Staged.image \\\n            | tee mac68k-smoke/staged-image-verify.log\n          grep -q 'Disk Copy 4.2' mac68k-smoke/staged-image-verify.log\n          grep -q "application 'Staged'" mac68k-smoke/staged-image-verify.log\n'''
    replace_once(path, marker, replacement)


def main() -> None:
    unpack_payload()
    vendor_machfs()
    patch_cmake()
    patch_installer()
    patch_tests()
    patch_readme()
    patch_formats()
    patch_install()
    patch_workflow()


if __name__ == "__main__":
    main()
