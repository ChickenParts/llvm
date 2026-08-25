#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]


def replace_once(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{path}: expected one match, found {count}: {old!r}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def replace_section(path: Path, start: str, end: str, body: str) -> None:
    text = path.read_text(encoding="utf-8")
    begin = text.find(start)
    if begin < 0:
        raise RuntimeError(f"{path}: missing section start {start!r}")
    finish = text.find(end, begin)
    if finish < 0:
        raise RuntimeError(f"{path}: missing section end {end!r}")
    path.write_text(text[:begin] + body + text[finish:], encoding="utf-8")


wrapper = ROOT / "llvm/utils/mac68k/mac68k-clang"
replace_once(
    wrapper,
    '''        result / "mac68k_resources.py",\n        result / "llvm_mac68k_pack.py",\n''',
    '''        result / "mac68k_resources.py",\n        result / "mac68k_rez.py",\n        result / "llvm_mac68k_pack.py",\n''',
)
replace_once(
    wrapper,
    '''    parser.add_argument("--mac68k-resource-fork")\n''',
    '''    parser.add_argument(\n        "--mac68k-input-resource-source",\n        action="append",\n        default=[],\n        metavar="PATH",\n    )\n    parser.add_argument("--mac68k-resource-fork")\n''',
)
replace_once(
    wrapper,
    '''            "  --mac68k-input-resource-fork PATH (repeatable)\\n"\n            "  --mac68k-resource-fork PATH\\n"\n''',
    '''            "  --mac68k-input-resource-fork PATH (repeatable)\\n"\n            "  --mac68k-input-resource-source PATH (repeatable)\\n"\n            "  --mac68k-resource-fork PATH\\n"\n''',
)
replace_once(
    wrapper,
    '''    if _is_compile_only(user_args):\n        _run([*common, *user_args], echo=options.mac68k_print_commands)\n        return 0\n''',
    '''    if _is_compile_only(user_args):\n        if options.mac68k_input_resource_source:\n            raise DriverError(\n                "--mac68k-input-resource-source is only valid for final links"\n            )\n        _run([*common, *user_args], echo=options.mac68k_print_commands)\n        return 0\n''',
)
replace_once(
    wrapper,
    '''        pack_command = [\n            sys.executable,\n''',
    '''        source_resource_fork: pathlib.Path | None = None\n        if options.mac68k_input_resource_source:\n            source_resource_fork = temporary_path / "SourceResources.rsrc"\n            _run(\n                [\n                    sys.executable,\n                    str(runtime / "mac68k_rez.py"),\n                    "compile",\n                    *options.mac68k_input_resource_source,\n                    "-o",\n                    str(source_resource_fork),\n                ],\n                echo=options.mac68k_print_commands,\n            )\n\n        pack_command = [\n            sys.executable,\n''',
)
replace_once(
    wrapper,
    '''        for resource_fork in options.mac68k_input_resource_fork:\n            pack_command.extend(("--input-resource-fork", resource_fork))\n        if options.mac68k_resource_fork:\n''',
    '''        for resource_fork in options.mac68k_input_resource_fork:\n            pack_command.extend(("--input-resource-fork", resource_fork))\n        if source_resource_fork is not None:\n            pack_command.extend(\n                ("--input-resource-fork", str(source_resource_fork))\n            )\n        if options.mac68k_resource_fork:\n''',
)

test_path = ROOT / "llvm/utils/mac68k/tests/test_wrapper_resources.py"
if test_path.exists():
    raise RuntimeError(f"{test_path}: file already exists")
test_path.write_text(
    '''#!/usr/bin/env python3\n# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.\n# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception\n\nfrom __future__ import annotations\n\nimport importlib.machinery\nimport importlib.util\nimport pathlib\nimport tempfile\nimport unittest\nfrom unittest import mock\n\nROOT = pathlib.Path(__file__).resolve().parents[1]\nWRAPPER = ROOT / "mac68k-clang"\nLOADER = importlib.machinery.SourceFileLoader("mac68k_clang_wrapper", str(WRAPPER))\nSPEC = importlib.util.spec_from_loader(LOADER.name, LOADER)\nassert SPEC is not None\nwrapper = importlib.util.module_from_spec(SPEC)\nLOADER.exec_module(wrapper)\n\n\nclass WrapperResourceSourceTests(unittest.TestCase):\n    @staticmethod\n    def _runtime(root: pathlib.Path) -> pathlib.Path:\n        runtime = root / "runtime"\n        runtime.mkdir()\n        (runtime / "include").mkdir()\n        for name in (\n            "crt0.s",\n            "runtime.s",\n            "cxxabi.c",\n            "mac68k.ld",\n            "mac68k_applesingle.py",\n            "mac68k_resources.py",\n            "mac68k_rez.py",\n            "llvm_mac68k_pack.py",\n            "mac68k_verify.py",\n        ):\n            (runtime / name).write_text("\\n", encoding="utf-8")\n        (runtime / "include/MacTypes.h").write_text("\\n", encoding="utf-8")\n        (runtime / "include/MacTraps.h").write_text("\\n", encoding="utf-8")\n        return runtime\n\n    def test_parser_accepts_repeatable_resource_sources(self) -> None:\n        options, unknown = wrapper._split_wrapper_args(\n            [\n                "--mac68k-input-resource-source",\n                "One.r",\n                "--mac68k-input-resource-source=Two.r",\n                "main.c",\n            ]\n        )\n        self.assertEqual(\n            options.mac68k_input_resource_source, ["One.r", "Two.r"]\n        )\n        self.assertEqual(unknown, ["main.c"])\n\n    def test_compile_only_rejects_resource_sources(self) -> None:\n        with tempfile.TemporaryDirectory() as directory_name:\n            root = pathlib.Path(directory_name)\n            runtime = self._runtime(root)\n            with mock.patch.dict(\n                wrapper.os.environ, {"MAC68K_RUNTIME_DIR": str(runtime)}\n            ):\n                with self.assertRaisesRegex(\n                    wrapper.DriverError, "only valid for final links"\n                ):\n                    wrapper.main(\n                        [\n                            "--mac68k-input-resource-source",\n                            "Resources.r",\n                            "-c",\n                            "main.c",\n                        ]\n                    )\n\n    def test_final_link_compiles_sources_before_packaging(self) -> None:\n        with tempfile.TemporaryDirectory() as directory_name:\n            root = pathlib.Path(directory_name)\n            runtime = self._runtime(root)\n            output = root / "Application.bin"\n            commands: list[list[str]] = []\n            with (\n                mock.patch.dict(\n                    wrapper.os.environ, {"MAC68K_RUNTIME_DIR": str(runtime)}\n                ),\n                mock.patch.object(wrapper, "_tool", return_value="clang-test"),\n                mock.patch.object(\n                    wrapper,\n                    "_run",\n                    side_effect=lambda command, *, echo: commands.append(\n                        list(command)\n                    ),\n                ),\n            ):\n                result = wrapper.main(\n                    [\n                        "--mac68k-no-verify",\n                        "--mac68k-input-resource-source",\n                        "One.r",\n                        "--mac68k-input-resource-source",\n                        "Two.r",\n                        "main.c",\n                        "-o",\n                        str(output),\n                    ]\n                )\n\n        self.assertEqual(result, 0)\n        rez = next(\n            command\n            for command in commands\n            if len(command) > 1 and command[1].endswith("mac68k_rez.py")\n        )\n        self.assertEqual(rez[2:5], ["compile", "One.r", "Two.r"])\n        pack = next(\n            command\n            for command in commands\n            if len(command) > 1 and command[1].endswith("llvm_mac68k_pack.py")\n        )\n        index = pack.index("--input-resource-fork")\n        self.assertTrue(pack[index + 1].endswith("SourceResources.rsrc"))\n\n\nif __name__ == "__main__":\n    unittest.main()\n''',
    encoding="utf-8",
)

python_unit = ROOT / "llvm/test/tools/llvm-mac68k-pack/python-unit.test"
replace_once(
    python_unit,
    '# RUN: %python %S/../../../utils/mac68k/tests/test_link_resources.py\n',
    '# RUN: %python %S/../../../utils/mac68k/tests/test_link_resources.py\n'
    '# RUN: %python %S/../../../utils/mac68k/tests/test_wrapper_resources.py\n',
)

readme = ROOT / "llvm/utils/mac68k/README.md"
replace_once(
    readme,
    'llvm-mac68k-pack\nllvm-mac68k-verify\n',
    'llvm-mac68k-pack\nllvm-mac68k-rez\nllvm-mac68k-verify\n',
)
replace_section(
    readme,
    "## Application resources\n",
    "## Single resident image\n",
    '''## Application resources\n\nSource-controlled resource declarations can be compiled and merged directly at\nthe final-link boundary:\n\n```sh\nclang --target=m68k-apple-classic \\\n  -Wl,--mac68k-input-resource-source,$PWD/Resources.r \\\n  -Wl,--mac68k-input-resource-source,$PWD/MoreResources.r \\\n  hello.c -o Hello.bin\n```\n\nThe option is repeatable. All source files are compiled together, so duplicate\nkeys across files are diagnosed before packaging. Prebuilt resource forks may\nbe mixed into the same link with `--mac68k-input-resource-fork`. Types, signed\nIDs, names, attributes, and payloads are preserved, while collisions with other\ninputs or generated `CODE`/`SIZE` resources are errors.\n\n`llvm-mac68k-rez` also provides standalone compilation, decompilation, and\nbyte-identical canonical round trips. See [RESOURCES.md](RESOURCES.md). Resource\nsource options are final-link controls and are rejected with `-r` or\n`--relocatable`.\n\n''',
)
replace_once(
    readme,
    "3. a clean-room Rez-compatible compiler/decompiler;\n",
    "3. richer Rez-compatible includes, expressions, templates, and typed resource constructors;\n",
)

install_doc = ROOT / "llvm/utils/mac68k/INSTALL.md"
replace_once(
    install_doc,
    "- resource-fork parsing and merging;\n",
    "- source resource compilation plus resource-fork parsing and merging;\n",
)
replace_once(
    install_doc,
    "llvm-mac68k-pack\nllvm-mac68k-verify\n",
    "llvm-mac68k-pack\nllvm-mac68k-rez\nllvm-mac68k-verify\n",
)
replace_section(
    install_doc,
    "## Resource inputs\n",
    "## AppleDouble\n",
    '''## Resource inputs\n\nCompile source-controlled resources directly during final link, optionally\nalongside prebuilt forks:\n\n```sh\nclang --target=m68k-apple-classic \\\n  -Wl,--mac68k-input-resource-source,$PWD/Resources.r \\\n  -Wl,--mac68k-input-resource-fork,Icons.rsrc \\\n  hello.c -o Hello.bin\n```\n\nBoth options are repeatable. The linker rejects duplicate resource keys and\ncollisions with generated `CODE` or `SIZE` records. `llvm-mac68k-rez` also\nprovides standalone compilation and decompilation.\n\n''',
)
replace_once(
    install_doc,
    "llvm-mac68k-pack\nllvm-mac68k-verify\nllvm-mac68k-segment\n",
    "llvm-mac68k-pack\nllvm-mac68k-rez\nllvm-mac68k-verify\nllvm-mac68k-segment\n",
)
replace_once(
    install_doc,
    '''`mac68k-clang` remains a compatibility frontend for the single-resident-image\npipeline. Native `clang --target=m68k-apple-classic` is the installed turnkey\ninterface and is required for integrated segment manifests and resident symbol\nresolution.\n''',
    '''`mac68k-clang` remains a compatibility frontend for the single-resident-image\npipeline and supports direct resource-source compilation. Native\n`clang --target=m68k-apple-classic` is the installed turnkey interface and is\nrequired for integrated segment manifests and resident symbol resolution.\n''',
)

driver_doc = ROOT / "llvm/utils/mac68k/DRIVER.md"
replace_section(
    driver_doc,
    "Application resources are repeatable final-link inputs:\n",
    "Useful output controls include:\n",
    '''Application resources may be supplied as source declarations, prebuilt\nresource forks, or both:\n\n```sh\nclang --target=m68k-apple-classic \\\n  -Wl,--mac68k-input-resource-source,$PWD/Resources.r \\\n  -Wl,--mac68k-input-resource-fork,Icons.rsrc \\\n  hello.c -o Hello.bin\n```\n\nBoth options are repeatable. Duplicate keys and attempts to replace generated\n`CODE` or `SIZE` resources are errors.\n\n''',
)
replace_once(
    driver_doc,
    "--mac68k-input-resource-fork PATH   (repeatable)\n",
    "--mac68k-input-resource-fork PATH   (repeatable)\n"
    "--mac68k-input-resource-source PATH (repeatable UTF-8 source)\n",
)
replace_once(
    driver_doc,
    '''`--mac68k-segment-manifest` is incompatible with `-r` and `--relocatable`,\nbecause an ELF partial link has no classic resource-packaging stage.\n''',
    '''`--mac68k-segment-manifest` and `--mac68k-input-resource-source` are\nincompatible with `-r` and `--relocatable`, because an ELF partial link has no\nclassic resource-packaging stage.\n''',
)
replace_once(
    driver_doc,
    '''`mac68k-clang` remains a source-tree and compatibility frontend around the same\nsingle-resident-image pipeline. Native `clang --target=m68k-apple-classic` is\nthe installed turnkey interface and is required for integrated segment\nmanifests and resident symbol resolution.\n''',
    '''`mac68k-clang` remains a source-tree and compatibility frontend around the same\nsingle-resident-image pipeline, including direct source-resource compilation.\nNative `clang --target=m68k-apple-classic` is the installed turnkey interface\nand is required for integrated segment manifests and resident symbol resolution.\n''',
)

workflow = ROOT / ".github/workflows/mac68k-bootstrap.yml"
replace_once(
    workflow,
    '''            clang/test/Driver/m68k-classic.c \\\n            clang/test/CodeGen/m68k-classic-pascal.c \\\n''',
    '''            clang/test/Driver/m68k-classic.c \\\n            clang/test/Driver/m68k-classic-resources.c \\\n            clang/test/CodeGen/m68k-classic-pascal.c \\\n''',
)
replace_once(
    workflow,
    '''          test -x stage/bin/llvm-mac68k-pack\n          test -x stage/bin/llvm-mac68k-verify\n''',
    '''          test -x stage/bin/llvm-mac68k-pack\n          test -x stage/bin/llvm-mac68k-rez\n          test -x stage/bin/llvm-mac68k-verify\n''',
)
replace_once(
    workflow,
    '''          stage/bin/llvm-mac68k-pack --help >/dev/null\n          stage/bin/llvm-mac68k-verify --help >/dev/null\n''',
    '''          stage/bin/llvm-mac68k-pack --help >/dev/null\n          stage/bin/llvm-mac68k-rez --help >/dev/null\n          stage/bin/llvm-mac68k-verify --help >/dev/null\n''',
)

marker = "      - name: Build C++ global and local-static lifetime smoke image\n"
text = workflow.read_text(encoding="utf-8")
if text.count(marker) != 1:
    raise RuntimeError(f"{workflow}: expected one C++ smoke marker")
resource_step = '''      - name: Compile source resources during a native final link\n        env:\n          MAC68K_RUNTIME_DIR: ${{ github.workspace }}/llvm/utils/mac68k\n          PYTHONPATH: ${{ github.workspace }}/llvm/utils/mac68k\n          SOURCE_DATE_EPOCH: '946684800'\n        run: |\n          set -euo pipefail\n          export PATH="$GITHUB_WORKSPACE/build/bin:$PATH"\n          cat > mac68k-smoke/Resources.r <<'EOF'\n          data 'STR ' (128, "Greeting", locked) { "Hello from Rez" };\n          EOF\n          build/bin/clang \\\n            --target=m68k-apple-classic \\\n            -Wl,--mac68k-input-resource-source,$PWD/mac68k-smoke/Resources.r \\\n            llvm/utils/mac68k/examples/minimal.c \\\n            -o mac68k-smoke/ResourceSource.bin\n          python3 - <<'PY'\n          import pathlib\n          from mac68k_resources import parse_resource_fork\n          from mac68k_segment_container import read_container\n\n          image = read_container(pathlib.Path('mac68k-smoke/ResourceSource.bin'))\n          resources = {\n              (item.resource_type, item.resource_id): item\n              for item in parse_resource_fork(image.resource_fork)\n          }\n          greeting = resources[(b'STR ', 128)]\n          assert greeting.name == b'Greeting'\n          assert greeting.attributes == 0x10\n          assert greeting.data == b'Hello from Rez'\n          PY\n\n'''
workflow.write_text(text.replace(marker, resource_step + marker, 1), encoding="utf-8")

print("resource-source follow-up staged")
