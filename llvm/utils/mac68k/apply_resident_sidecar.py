#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import textwrap
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
MAC68K = ROOT / "llvm" / "utils" / "mac68k"


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise SystemExit(
            f"{path}: expected one replacement site, found {count}: {old[:80]!r}"
        )
    path.write_text(text.replace(old, new), encoding="utf-8")


container = MAC68K / "mac68k_segment_container.py"
replace_once(
    container,
    """    _MACBINARY_MIN_VERSION,\n    _MACBINARY_VERSION,\n    _SEGMENT_HEADER_SIZE,\n""",
    """    _MACBINARY_MIN_VERSION,\n    _MACBINARY_VERSION,\n    _RUNTIME_HEADER,\n    _RUNTIME_HEADER_SIZE,\n    _RUNTIME_MAGIC,\n    _RUNTIME_VERSION,\n    _SEGMENT_HEADER_SIZE,\n""",
)
replace_once(
    container,
    """from mac68k_resources import parse_resource_fork\n\ntry:\n""",
    """from mac68k_elf import ELF32M68k\nfrom mac68k_resources import parse_resource_fork\n\ntry:\n""",
)
replace_once(
    container,
    """from mac68k_segment_elf import (\n    LinkedSegment,\n    ResolvedExport,\n    resolve_manifest,\n)\n""",
    """from mac68k_segment_elf import (\n    LinkedSegment,\n    ResolvedExport,\n    resolve_manifest,\n    resolve_resident_exports,\n)\n""",
)
replace_once(
    container,
    """def repack_application(\n    base: ContainerImage,\n    manifest: SegmentManifest,\n    *,\n    resident_exports: Sequence[ResolvedExport] = (),\n) -> tuple[bytes, tuple[LinkedSegment, ...]]:\n""",
    """def _packaged_runtime_image(code_one: bytes) -> bytes:\n    if len(code_one) < _SEGMENT_HEADER_SIZE + _RUNTIME_HEADER_SIZE:\n        raise PackError(\"base CODE 1 is truncated\")\n    runtime = code_one[_SEGMENT_HEADER_SIZE:]\n    magic, version, image_size, table_offset, relocation_count = (\n        _RUNTIME_HEADER.unpack_from(runtime)\n    )\n    if magic != _RUNTIME_MAGIC or version != _RUNTIME_VERSION:\n        raise PackError(\"base CODE 1 has an unsupported runtime header\")\n    if image_size < _RUNTIME_HEADER_SIZE or image_size > len(runtime):\n        raise PackError(\"base CODE 1 has an invalid runtime image size\")\n    if table_offset != image_size:\n        raise PackError(\n            \"base CODE 1 has an invalid relocation-table offset\"\n        )\n    if table_offset + relocation_count * 2 != len(runtime):\n        raise PackError(\"base CODE 1 has an invalid relocation table\")\n    return runtime[_RUNTIME_HEADER_SIZE:image_size]\n\n\ndef repack_application(\n    base: ContainerImage,\n    manifest: SegmentManifest,\n    *,\n    resident_exports: Sequence[ResolvedExport] = (),\n    resident_elf: pathlib.Path | None = None,\n) -> tuple[bytes, tuple[LinkedSegment, ...]]:\n""",
)
replace_once(
    container,
    """    linked = resolve_manifest(manifest)\n    generated = build_segmented_code_resources(\n        code_one.data[_SEGMENT_HEADER_SIZE:],\n        entry_offset,\n        linked,\n        resident_exports=resident_exports,\n""",
    """    resolved_resident = tuple(resident_exports)\n    expected_entries = tuple(\n        (export.name, export.symbol)\n        for export in manifest.resident_exports\n    )\n    actual_entries = tuple(\n        (export.name, export.symbol) for export in resolved_resident\n    )\n    if resolved_resident and resident_elf is not None:\n        raise PackError(\n            \"resident exports and a resident ELF sidecar cannot both be \"\n            \"provided\"\n        )\n    if resolved_resident and actual_entries != expected_entries:\n        raise PackError(\n            \"resolved resident exports do not match the segment manifest\"\n        )\n\n    if manifest.resident_exports and not resolved_resident:\n        if resident_elf is None:\n            raise PackError(\n                \"segment manifest declares resident_exports but no resident \"\n                \"ELF sidecar was provided\"\n            )\n        resident = ELF32M68k.read(resident_elf)\n        resident_image, _entry, _rebases = (\n            resident.extract_runtime_image()\n        )\n        expected_image = _packaged_runtime_image(code_one.data)\n        if resident_image != expected_image:\n            raise PackError(\n                f\"{resident.source}: resident ELF image does not match \"\n                \"packaged CODE 1; the sidecar is stale or belongs to \"\n                \"another application\"\n            )\n        resolved_resident = resolve_resident_exports(\n            resident, manifest\n        )\n    elif resident_elf is not None:\n        raise PackError(\n            \"--resident-elf requires resident_exports in the segment \"\n            \"manifest\"\n        )\n\n    linked = resolve_manifest(manifest)\n    generated = build_segmented_code_resources(\n        code_one.data[_SEGMENT_HEADER_SIZE:],\n        entry_offset,\n        linked,\n        resident_exports=resolved_resident,\n""",
)

segments = MAC68K / "mac68k_segments.py"
replace_once(
    segments,
    """    pack_parser.add_argument(\n        \"-o\", \"--output\", type=pathlib.Path, required=True\n    )\n    pack_parser.add_argument(\n        \"--format\",\n""",
    """    pack_parser.add_argument(\n        \"-o\", \"--output\", type=pathlib.Path, required=True\n    )\n    pack_parser.add_argument(\n        \"--resident-elf\",\n        type=pathlib.Path,\n        help=(\n            \"resident ELF sidecar used to resolve resident_exports; its \"\n            \"runtime image must exactly match packaged CODE 1\"\n        ),\n    )\n    pack_parser.add_argument(\n        \"--format\",\n""",
)
replace_once(
    segments,
    """        if args.command == \"pack\":\n            if args.manifest.resident_exports:\n                raise PackError(\n                    \"low-level pack cannot resolve resident_exports; \"\n                    \"use clang -Wl,--mac68k-segment-manifest or omit them\"\n                )\n            base = read_container(args.input)\n            resource_fork, linked = repack_application(\n                base, args.manifest\n            )\n""",
    """        if args.command == \"pack\":\n            base = read_container(args.input)\n            resource_fork, linked = repack_application(\n                base,\n                args.manifest,\n                resident_elf=args.resident_elf,\n            )\n""",
)

docs = MAC68K / "SEGMENTS.md"
replace_once(
    docs,
    """A low-level `pack` can add extension segments to an existing single-segment\napplication when the manifest has no `resident_exports`. Resolving resident\nsymbol offsets requires the retained resident ELF, so manifests containing\nresident exports must use the normal Clang final link.\n""",
    """A low-level `pack` can add extension segments to an existing single-segment\napplication. When the manifest contains `resident_exports`, retain the exact\nresident ELF used to produce the base application and pass it back to the\nrepacker:\n\n```sh\nllvm-mac68k-segment pack \\\n  Application.base.bin segments.json \\\n  --resident-elf Application.elf \\\n  -o Application.bin\n```\n\nThe repacker compares the sidecar's exact `.mac68k.image` bytes with the runtime\nimage already packaged in `CODE 1` before resolving any resident symbol. A stale\nsidecar or an ELF from another application is rejected. A manifest without\n`resident_exports` must omit `--resident-elf`.\n""",
)

test_path = MAC68K / "tests" / "test_segment_resident_sidecar.py"
test_path.write_text(
    textwrap.dedent(
        '''\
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
                image: bytes = b"\\x4e\\x71\\x4e\\x75",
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
                    payload=b"\\x4e\\x75",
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
                image = b"\\x4e\\x71\\x4e\\x75"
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
        '''
    ),
    encoding="utf-8",
)

lit = ROOT / "llvm" / "test" / "tools" / "llvm-mac68k-pack" / "python-unit.test"
lit_text = lit.read_text(encoding="utf-8")
run_line = (
    "# RUN: %python %S/../../../utils/mac68k/tests/"
    "test_segment_resident_sidecar.py\n"
)
if run_line not in lit_text:
    lit.write_text(lit_text + run_line, encoding="utf-8")
