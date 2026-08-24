#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import pathlib
import sys
import unittest
from types import SimpleNamespace
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_common as common
import mac68k_formats as formats
import mac68k_segment_container as container
import mac68k_segments as segments


class ResidentSidecarTests(unittest.TestCase):
    @staticmethod
    def _base(
        image: bytes = b"\x4e\x71\x4e\x75",
    ) -> container.ContainerImage:
        runtime = common._RUNTIME_HEADER.pack(
            common._RUNTIME_MAGIC,
            common._RUNTIME_VERSION,
            common._RUNTIME_HEADER_SIZE + len(image),
            common._RUNTIME_HEADER_SIZE + len(image),
            0,
        ) + image
        code_zero, code_one = formats.build_code_resources(
            runtime,
            common._SEGMENT_HEADER_SIZE
            + common._RUNTIME_HEADER_SIZE,
        )
        resource_fork = formats.build_resource_fork(
            (code_zero, code_one, formats.build_size_resource())
        )
        return container.ContainerImage(
            resource_fork,
            "Application",
            "LLVM",
            "resource-fork",
        )

    @staticmethod
    def _manifest(
        *, residents: tuple[str, ...] = ("ResidentBump",)
    ) -> object:
        return SimpleNamespace(
            resident_exports=tuple(
                SimpleNamespace(name=name, symbol=name)
                for name in residents
            )
        )

    @staticmethod
    def _linked_segment() -> object:
        return SimpleNamespace(
            segment_id=2,
            payload=b"\x4e\x75",
            exports=(
                SimpleNamespace(
                    name="ExtensionEntry",
                    symbol=(
                        "__mac68k_segment_2_ExtensionEntry"
                    ),
                    offset=common._SEGMENT_HEADER_SIZE,
                ),
            ),
            attributes=0,
        )

    def test_matching_resident_elf_resolves_exports(self) -> None:
        image = b"\x4e\x71\x4e\x75"
        resident = SimpleNamespace(
            source="Application.elf",
            extract_runtime_image=lambda: (image, 0, ()),
        )
        resolved = (
            SimpleNamespace(
                name="ResidentBump",
                symbol="ResidentBump",
                offset=(
                    common._SEGMENT_HEADER_SIZE
                    + common._RUNTIME_HEADER_SIZE
                    + 2
                ),
            ),
        )
        manifest = self._manifest()

        with (
            mock.patch.object(
                container.ELF32M68k,
                "read",
                return_value=resident,
            ) as read,
            mock.patch.object(
                container,
                "resolve_resident_exports",
                return_value=resolved,
            ) as resolve,
            mock.patch.object(
                container,
                "resolve_manifest",
                return_value=(self._linked_segment(),),
            ),
        ):
            resource_fork, linked = (
                container.repack_application(
                    self._base(image),
                    manifest,
                    resident_elf=pathlib.Path(
                        "Application.elf"
                    ),
                )
            )

        read.assert_called_once_with(
            pathlib.Path("Application.elf")
        )
        resolve.assert_called_once_with(resident, manifest)
        self.assertEqual(len(linked), 1)
        self.assertEqual(
            container.verify_segmented_resource_fork(
                resource_fork
            ),
            (2, 3),
        )

    def test_rejects_stale_or_wrong_resident_elf(self) -> None:
        resident = SimpleNamespace(
            source="Wrong.elf",
            extract_runtime_image=lambda: (b"wrong", 0, ()),
        )
        with (
            mock.patch.object(
                container.ELF32M68k,
                "read",
                return_value=resident,
            ),
            mock.patch.object(
                container, "resolve_manifest"
            ) as resolve_manifest,
        ):
            with self.assertRaisesRegex(
                common.PackError,
                "does not match packaged CODE 1",
            ):
                container.repack_application(
                    self._base(),
                    self._manifest(),
                    resident_elf=pathlib.Path("Wrong.elf"),
                )
        resolve_manifest.assert_not_called()

    def test_rejects_mismatched_entry_or_rebases(self) -> None:
        image = b"\x4e\x71\x4e\x75"
        cases = (
            ((image, 2, ()), "entry point"),
            ((image, 0, (0,)), "load-time rebases"),
        )
        for identity, message in cases:
            with self.subTest(message=message):
                resident = SimpleNamespace(
                    source="Wrong.elf",
                    extract_runtime_image=lambda value=identity: value,
                )
                with (
                    mock.patch.object(
                        container.ELF32M68k,
                        "read",
                        return_value=resident,
                    ),
                    mock.patch.object(
                        container, "resolve_manifest"
                    ) as resolve_manifest,
                ):
                    with self.assertRaisesRegex(
                        common.PackError, message
                    ):
                        container.repack_application(
                            self._base(image),
                            self._manifest(),
                            resident_elf=pathlib.Path("Wrong.elf"),
                        )
                resolve_manifest.assert_not_called()

    def test_resident_exports_require_sidecar(self) -> None:
        with self.assertRaisesRegex(
            common.PackError, "no resident ELF sidecar"
        ):
            container.repack_application(
                self._base(), self._manifest()
            )

    def test_native_path_accepts_pre_resolved_entries(self) -> None:
        resolved = (
            SimpleNamespace(
                name="ResidentBump",
                symbol="ResidentBump",
                offset=(
                    common._SEGMENT_HEADER_SIZE
                    + common._RUNTIME_HEADER_SIZE
                    + 2
                ),
            ),
        )
        with mock.patch.object(
            container,
            "resolve_manifest",
            return_value=(self._linked_segment(),),
        ):
            resource_fork, _linked = (
                container.repack_application(
                    self._base(),
                    self._manifest(),
                    resident_exports=resolved,
                )
            )
        self.assertEqual(
            container.verify_segmented_resource_fork(
                resource_fork
            ),
            (2, 3),
        )

    def test_rejects_ambiguous_or_unrequested_sidecar(self) -> None:
        resolved = (
            SimpleNamespace(
                name="ResidentBump",
                symbol="ResidentBump",
                offset=(
                    common._SEGMENT_HEADER_SIZE
                    + common._RUNTIME_HEADER_SIZE
                ),
            ),
        )
        with self.assertRaisesRegex(
            common.PackError, "cannot both"
        ):
            container.repack_application(
                self._base(),
                self._manifest(),
                resident_exports=resolved,
                resident_elf=pathlib.Path("Application.elf"),
            )
        with self.assertRaisesRegex(
            common.PackError, "requires resident_exports"
        ):
            container.repack_application(
                self._base(),
                self._manifest(residents=()),
                resident_elf=pathlib.Path("Application.elf"),
            )

    def test_low_level_pack_forwards_resident_elf(self) -> None:
        manifest = self._manifest()
        base = self._base()
        output = pathlib.Path("Output.bin")
        linked = (self._linked_segment(),)

        with (
            mock.patch.object(
                segments,
                "load_manifest",
                return_value=manifest,
            ),
            mock.patch.object(
                segments, "read_container", return_value=base
            ),
            mock.patch.object(
                segments,
                "repack_application",
                return_value=(base.resource_fork, linked),
            ) as repack,
            mock.patch.object(
                segments,
                "verify_segmented_resource_fork",
                return_value=(2, 3),
            ),
            mock.patch.object(
                segments,
                "write_container",
                return_value=(output,),
            ),
        ):
            result = segments.main(
                [
                    "pack",
                    "Base.bin",
                    "segments.json",
                    "--resident-elf",
                    "Application.elf",
                    "-o",
                    str(output),
                ]
            )

        self.assertEqual(result, 0)
        repack.assert_called_once_with(
            base,
            manifest,
            resident_elf=pathlib.Path("Application.elf"),
        )


if __name__ == "__main__":
    unittest.main()
