#!/usr/bin/env python3
from __future__ import annotations

import contextlib
import io
import json
import pathlib
import sys
import tempfile
import unittest
from unittest import mock

ROOT = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import mac68k_common as common
import mac68k_segment_manifest as manifest_module
import mac68k_segment_elf as segment_elf
import mac68k_segments as segments


class ManifestInputTests(unittest.TestCase):
    def _write(self, root: pathlib.Path, inputs: list[str]) -> pathlib.Path:
        path = root / 'segments.json'
        path.write_text(json.dumps({
            'version': 1,
            'segments': [{
                'id': 2,
                'elf': 'build/code2.elf',
                'exports': ['Foo'],
                'inputs': inputs,
            }],
        }), encoding='utf-8')
        return path

    def test_resolves_path_bearing_linker_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest = manifest_module.load_manifest(self._write(root, [
                'obj/foo.o',
                '-Llib',
                '--library-path=altlib',
                '@args.rsp',
                '-lhelper',
                '--start-group',
                '--end-group',
            ]))
            spec = manifest.segment(2)
            self.assertEqual(spec.elf_path, (root / 'build/code2.elf').resolve())
            self.assertEqual(spec.inputs, (
                str((root / 'obj/foo.o').resolve()),
                '-L' + str((root / 'lib').resolve()),
                '--library-path=' + str((root / 'altlib').resolve()),
                '@' + str((root / 'args.rsp').resolve()),
                '-lhelper',
                '--start-group',
                '--end-group',
            ))

    def test_rejects_managed_output_or_link_mode_options(self) -> None:
        for value in ('-o', '-obad.elf', '--output=x', '-r', '--relocatable',
                      '-shared', '--shared', '-pie', '--pie', '-T', '-Tother.ld', '--script=x'):
            with self.subTest(value=value), tempfile.TemporaryDirectory() as directory:
                root = pathlib.Path(directory)
                with self.assertRaisesRegex(common.PackError, 'managed segment link'):
                    manifest_module.load_manifest(self._write(root, [value]))

    def test_rejects_output_elf_as_input(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            path = root / 'segments.json'
            path.write_text(json.dumps({
                'version': 1,
                'segments': [{
                    'id': 2,
                    'elf': 'code2.elf',
                    'exports': ['Foo'],
                    'inputs': ['code2.elf'],
                }],
            }), encoding='utf-8')
            with self.assertRaisesRegex(common.PackError, 'output ELF'):
                manifest_module.load_manifest(path)

    def test_requires_string_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            path = root / 'segments.json'
            path.write_text(json.dumps({
                'version': 1,
                'segments': [{
                    'id': 2,
                    'elf': 'code2.elf',
                    'exports': ['Foo'],
                    'inputs': ['foo.o', 7],
                }],
            }), encoding='utf-8')
            with self.assertRaisesRegex(common.PackError, 'only strings'):
                manifest_module.load_manifest(path)


class BuildCommandTests(unittest.TestCase):
    def _manifest(self, root: pathlib.Path) -> manifest_module.SegmentManifest:
        path = root / 'segments.json'
        path.write_text(json.dumps({
            'version': 1,
            'segments': [
                {
                    'id': 2,
                    'elf': 'code2.elf',
                    'exports': ['Foo'],
                    'inputs': ['foo.o'],
                },
                {
                    'id': 3,
                    'elf': 'code3.elf',
                    'exports': ['Bar'],
                },
            ],
        }), encoding='utf-8')
        return manifest_module.load_manifest(path)

    @staticmethod
    def _linked(spec):
        return segments.LinkedSegment(
            spec.segment_id,
            b'code',
            tuple(
                segments.ResolvedExport(
                    export.name, export.symbol, common._SEGMENT_HEADER_SIZE
                )
                for export in spec.exports
            ),
            spec.attributes,
            str(spec.elf_path),
        )

    def test_build_links_manifest_inputs_and_validates_sidecars(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest = self._manifest(root)
            calls = []

            def link(spec, inputs, **kwargs):
                calls.append(('link', spec.segment_id, list(inputs), kwargs))
                return self._linked(spec)

            def resolve(spec):
                calls.append(('resolve', spec.segment_id))
                return self._linked(spec)

            with (
                mock.patch.object(segments, 'link_segment', side_effect=link),
                mock.patch.object(segments, 'resolve_segment', side_effect=resolve),
            ):
                result = segments.build_manifest_segments(
                    manifest,
                    linker='ld.lld-test',
                    script=root / 'segment.ld',
                )

        self.assertEqual([item.segment_id for item in result], [2, 3])
        self.assertEqual(calls[0][0:2], ('link', 2))
        self.assertEqual(calls[0][2], [str((root / 'foo.o').resolve())])
        self.assertEqual(calls[1], ('resolve', 3))

    def test_imports_are_assembled_before_manifest_link(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            path = root / 'segments.json'
            path.write_text(json.dumps({
                'version': 1,
                'resident_exports': ['Resident'],
                'segments': [{
                    'id': 2,
                    'elf': 'code2.elf',
                    'exports': ['Foo'],
                    'imports': ['Resident'],
                    'inputs': ['foo.o'],
                }],
            }), encoding='utf-8')
            manifest = manifest_module.load_manifest(path)
            import_object = root / 'imports.o'
            captured = {}

            with (
                mock.patch.object(
                    segments,
                    '_compile_import_stubs',
                    return_value=import_object,
                ) as compile_imports,
                mock.patch.object(
                    segments,
                    'link_segment',
                    side_effect=lambda spec, inputs, **kwargs: (
                        captured.update(inputs=list(inputs))
                        or self._linked(spec)
                    ),
                ),
            ):
                segments.build_manifest_segments(
                    manifest,
                    clang='clang-test',
                    linker='ld.lld-test',
                )

        compile_imports.assert_called_once()
        self.assertEqual(captured['inputs'], [
            str((root / 'foo.o').resolve()),
            str(import_object),
        ])

    def test_build_subcommand_reports_linked_and_validated_segments(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest = self._manifest(root)
            linked = tuple(self._linked(spec) for spec in manifest.segments)
            output = io.StringIO()
            with (
                mock.patch.object(
                    segments, "build_manifest_segments", return_value=linked
                ) as build,
                contextlib.redirect_stdout(output),
            ):
                result = segments.main([
                    "build",
                    str(manifest.path),
                    "--clang",
                    "clang-test",
                    "--ld-lld",
                    "ld.lld-test",
                ])

        self.assertEqual(result, 0)
        build.assert_called_once()
        self.assertIn("linked CODE 2", output.getvalue())
        self.assertIn("validated CODE 3", output.getvalue())

    def test_link_subcommand_uses_manifest_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest = self._manifest(root)
            spec = manifest.segment(2)
            linked = self._linked(spec)
            output = io.StringIO()
            with (
                mock.patch.object(
                    segments, "_find_tool", return_value="ld.lld-test"
                ),
                mock.patch.object(
                    segments, "_link_one_segment", return_value=linked
                ) as link_one,
                contextlib.redirect_stdout(output),
            ):
                result = segments.main([
                    "link",
                    str(manifest.path),
                    "--segment",
                    "2",
                ])

        self.assertEqual(result, 0)
        self.assertEqual(
            link_one.call_args.args[2], list(spec.inputs)
        )
        self.assertIn("CODE 2", output.getvalue())

    def test_link_subcommand_accepts_options_after_manifest_and_raw_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            manifest = self._manifest(root)
            spec = manifest.segment(3)
            linked = self._linked(spec)
            with (
                mock.patch.object(
                    segments, "_find_tool", return_value="ld.lld-test"
                ),
                mock.patch.object(
                    segments, "_link_one_segment", return_value=linked
                ) as link_one,
                contextlib.redirect_stdout(io.StringIO()),
            ):
                result = segments.main([
                    "link",
                    str(manifest.path),
                    "--segment",
                    "3",
                    "--",
                    "override.o",
                    "-Llibrary",
                ])

        self.assertEqual(result, 0)
        self.assertEqual(
            link_one.call_args.args[2], ["override.o", "-Llibrary"]
        )

    def test_resolve_manifest_auto_builds_declared_inputs(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            manifest = self._manifest(pathlib.Path(directory))
            sentinel = (object(), object())
            with mock.patch.object(
                segments, "build_manifest_segments", return_value=sentinel
            ) as build:
                self.assertIs(segment_elf.resolve_manifest(manifest), sentinel)
            build.assert_called_once_with(manifest)

    def test_tool_discovery_reuses_parent_linker_options(self) -> None:
        cases = (
            ("MAC68K_CLANG", "--mac68k-clang", "/opt/llvm/bin/clang"),
            ("MAC68K_LD_LLD", "--mac68k-ld-lld", "/opt/llvm/bin/ld.lld"),
        )
        for environment, option, expected in cases:
            with (
                self.subTest(environment=environment),
                mock.patch.object(sys, "argv", ["mac68k_link.py", option, expected]),
                mock.patch.dict(segments.os.environ, {}, clear=True),
                mock.patch.object(segments.shutil, "which", return_value=None),
            ):
                self.assertEqual(
                    segments._find_tool(None, environment, ("missing",)),
                    expected,
                )

    def test_link_input_selection_rejects_two_sources(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            manifest = self._manifest(pathlib.Path(directory))
            spec = manifest.segment(2)
            with self.assertRaisesRegex(common.PackError, 'both'):
                segments._command_line_inputs(spec, ['--', 'override.o'])
            self.assertEqual(
                segments._command_line_inputs(spec, []),
                list(spec.inputs),
            )


if __name__ == '__main__':
    unittest.main()
