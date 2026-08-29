#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

from __future__ import annotations

import importlib.util
import json
import pathlib
import sys
import tempfile
import unittest

MAC68K_DIR = pathlib.Path(__file__).resolve().parents[1]
REPOSITORY_ROOT = MAC68K_DIR.parents[2]
MODULE_PATH = MAC68K_DIR / "mac68k_libc.py"
SPEC = importlib.util.spec_from_file_location("mac68k_libc_tested", MODULE_PATH)
assert SPEC is not None and SPEC.loader is not None
libc = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = libc
SPEC.loader.exec_module(libc)


class LibcInstallTests(unittest.TestCase):
    def make_install(self, root: pathlib.Path) -> pathlib.Path:
        prefix = root / "prefix"
        archive = prefix / "lib" / libc.TARGET_TRIPLE / "libc.a"
        archive.parent.mkdir(parents=True)
        archive.write_bytes(b"!<arch>\nLLVM-libc")
        include = prefix / "include"
        include.mkdir()
        for name in libc.EXPECTED_PUBLIC_HEADERS:
            (include / name).write_text(f"/* generated {name} */\n", encoding="utf-8")
        internal = include / "llvm-libc-types" / "size_t.h"
        internal.parent.mkdir()
        internal.write_text("typedef __SIZE_TYPE__ size_t;\n", encoding="utf-8")
        return prefix

    def test_stage_overlays_headers_and_writes_manifest(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            prefix = self.make_install(root)
            runtime = root / "runtime"
            (runtime / "include").mkdir(parents=True)
            (runtime / "include" / "stdlib.h").write_text(
                "/* bootstrap */\n", encoding="utf-8"
            )

            manifest = libc.stage_install(prefix, runtime)

            self.assertEqual(manifest["format"], libc.MANIFEST_FORMAT)
            self.assertEqual(manifest["target"], libc.TARGET_TRIPLE)
            self.assertEqual(
                (runtime / "include" / "stdlib.h").read_text(encoding="utf-8"),
                "/* generated stdlib.h */\n",
            )
            self.assertTrue((runtime / "include" / "llvm-libc-types" / "size_t.h").is_file())
            self.assertEqual((runtime / "lib" / "libc.a").read_bytes()[:8], b"!<arch>\n")
            self.assertEqual(libc.verify_runtime(runtime)["archive"], manifest["archive"])

    def test_verify_rejects_corruption(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            prefix = self.make_install(root)
            runtime = root / "runtime"
            libc.stage_install(prefix, runtime)
            (runtime / "include" / "string.h").write_text("corrupt\n", encoding="utf-8")
            with self.assertRaisesRegex(libc.LibcToolError, "(size|checksum) mismatch"):
                libc.verify_runtime(runtime)

    def test_stage_rejects_non_archive(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            prefix = self.make_install(root)
            (prefix / "lib" / libc.TARGET_TRIPLE / "libc.a").write_bytes(b"not ar\n")
            with self.assertRaisesRegex(libc.LibcToolError, "not an ar archive"):
                libc.stage_install(prefix, root / "runtime")

    def test_stage_requires_complete_public_headers(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            prefix = self.make_install(root)
            (prefix / "include" / "errno.h").unlink()
            with self.assertRaisesRegex(libc.LibcToolError, "missing errno.h"):
                libc.stage_install(prefix, root / "runtime")

    def test_build_plan_uses_install_libc_target(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            root = pathlib.Path(temporary_name)
            (root / "runtimes").mkdir()
            (root / "libc").mkdir()
            (root / "runtimes" / "CMakeLists.txt").write_text("\n", encoding="utf-8")
            (root / "libc" / "CMakeLists.txt").write_text("\n", encoding="utf-8")
            clang = root / "clang"
            clangxx = root / "clang++"
            cmake = root / "cmake"
            for program in (clang, clangxx, cmake):
                program.write_text("\n", encoding="utf-8")

            plan = libc.make_build_plan(
                source_root=root,
                build_dir=root / "build",
                install_prefix=root / "stage",
                runtime_dir=root / "runtime",
                clang=clang,
                clangxx=clangxx,
                cmake=cmake,
                generator="Ninja",
                build_type="Release",
                jobs=7,
                cmake_arguments=("-DLIBC_CMAKE_VERBOSE_LOGGING=ON",),
            )

            self.assertIn("-DLLVM_ENABLE_RUNTIMES=libc", plan.configure_command)
            self.assertIn("-DLLVM_LIBC_FULL_BUILD=ON", plan.configure_command)
            self.assertIn(
                f"-DLIBC_TARGET_TRIPLE={libc.TARGET_TRIPLE}", plan.configure_command
            )
            self.assertIn("-DLLVM_ENABLE_PER_TARGET_RUNTIME_DIR=OFF", plan.configure_command)
            self.assertIn("-DLIBC_ENABLE_USE_BY_CLANG=OFF", plan.configure_command)
            self.assertIn("-DLLVM_LIBC_ENABLE_LINTING=OFF", plan.configure_command)
            self.assertIn("install-libc", plan.build_command)
            self.assertEqual(plan.build_command[-2:], ("--parallel", "7"))

    def test_tool_is_installed_by_both_toolchain_layouts(self) -> None:
        cmake = (MAC68K_DIR / "CMakeLists.txt").read_text(encoding="utf-8")
        installer = (MAC68K_DIR / "install.sh").read_text(encoding="utf-8")

        for name in ("mac68k_libc.py", "llvm-mac68k-libc", "LIBC.md"):
            self.assertIn(name, cmake)
            self.assertIn(name, installer)
        self.assertIn('set(MAC68K_TOOL_MODULE "mac68k_libc")', cmake)
        self.assertIn(
            "exec python3 '$runtime_dir/mac68k_libc.py'", installer
        )

    def test_install_libc_only_depends_on_an_existing_startup_target(self) -> None:
        library_cmake = (
            REPOSITORY_ROOT / "libc" / "lib" / "CMakeLists.txt"
        ).read_text(encoding="utf-8")
        self.assertIn("if(TARGET libc-startup)", library_cmake)
        self.assertNotIn(
            "if(NOT LIBC_TARGET_OS_IS_BAREMETAL)\n  # For now", library_cmake
        )

    def test_manifest_rejects_path_traversal(self) -> None:
        with tempfile.TemporaryDirectory() as temporary_name:
            runtime = pathlib.Path(temporary_name)
            (runtime / "lib").mkdir()
            archive = runtime / "lib" / "libc.a"
            archive.write_bytes(b"!<arch>\n")
            manifest = {
                "format": libc.MANIFEST_FORMAT,
                "version": libc.MANIFEST_VERSION,
                "target": libc.TARGET_TRIPLE,
                "archive": {
                    "path": "lib/libc.a",
                    "bytes": archive.stat().st_size,
                    "sha256": libc._sha256(archive),
                },
                "headers": [
                    {"path": "../escape.h", "bytes": 0, "sha256": "0" * 64}
                ],
            }
            (runtime / "lib" / "libc.manifest.json").write_text(
                json.dumps(manifest), encoding="utf-8"
            )
            with self.assertRaisesRegex(libc.LibcToolError, "unsafe manifest path"):
                libc.verify_runtime(runtime)


if __name__ == "__main__":
    unittest.main()
