#!/usr/bin/env python3
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import copy
import dataclasses
import importlib.util
import json
import pathlib
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
MODULEGEN_PATH = ROOT / "api" / "modulegen.py"
SPEC = importlib.util.spec_from_file_location("mac68k_modulegen_cli", MODULEGEN_PATH)
assert SPEC is not None and SPEC.loader is not None
modulegen = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = modulegen
SPEC.loader.exec_module(modulegen)


class ResourceCatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.loaded = modulegen.load_module(ROOT, "Resources")
        cls.outputs = modulegen.render_outputs(cls.loaded)
        cls.by_name = {item["name"]: item for item in cls.loaded.routines}

    def test_checked_in_outputs_are_deterministic(self) -> None:
        modulegen.check_outputs(self.loaded, self.outputs)
        with tempfile.TemporaryDirectory() as directory:
            root = pathlib.Path(directory)
            generated = dataclasses.replace(self.loaded, root=root)
            modulegen.write_outputs(generated, self.outputs)
            for relative, expected in self.outputs.items():
                self.assertEqual((root / relative).read_text(encoding="utf-8"), expected)

    def test_core_resource_surface_is_present(self) -> None:
        expected = {
            "InitResources", "CurResFile", "ResError", "UseResFile",
            "CloseResFile", "SetResLoad", "CountTypes", "CountResources",
            "GetIndResource", "GetResource", "Get1Resource",
            "GetNamedResource", "Get1NamedResource", "LoadResource",
            "ReleaseResource", "DetachResource", "HomeResFile",
            "GetResAttrs", "SetResAttrs", "ChangedResource",
            "RemoveResource", "UpdateResFile", "WriteResource",
            "GetResourceSizeOnDisk", "GetMaxResourceSize",
        }
        self.assertEqual(set(self.by_name), expected)

    def test_known_traps_and_stack_results(self) -> None:
        expected_traps = {
            "InitResources": "0xA995",
            "CurResFile": "0xA994",
            "ResError": "0xA9AF",
            "UseResFile": "0xA998",
            "CloseResFile": "0xA99A",
            "SetResLoad": "0xA99B",
            "CountTypes": "0xA99E",
            "CountResources": "0xA99C",
            "GetIndResource": "0xA99D",
            "GetResource": "0xA9A0",
            "Get1Resource": "0xA81F",
            "GetNamedResource": "0xA9A1",
            "Get1NamedResource": "0xA820",
            "LoadResource": "0xA9A2",
            "ReleaseResource": "0xA9A3",
            "DetachResource": "0xA992",
            "HomeResFile": "0xA9A4",
            "GetResAttrs": "0xA9A6",
            "SetResAttrs": "0xA9A7",
            "ChangedResource": "0xA9AA",
            "RemoveResource": "0xA9AD",
            "UpdateResFile": "0xA999",
            "WriteResource": "0xA9B0",
            "GetResourceSizeOnDisk": "0xA9A5",
            "GetMaxResourceSize": "0xA821",
        }
        self.assertEqual(
            {name: item["bridge"]["trap_words"][0] for name, item in self.by_name.items()},
            expected_traps,
        )
        self.assertEqual(self.by_name["GetResource"]["bridge"]["result"],
                         {"kind": "stack", "width": "long"})
        self.assertEqual(self.by_name["CurResFile"]["bridge"]["result"],
                         {"kind": "stack", "width": "word"})

    def test_generated_stack_order_and_boolean_promotion(self) -> None:
        header = self.outputs[pathlib.Path("include/Resources.h")]
        get_resource = header[header.index("Handle GetResource("):header.index("Handle Get1Resource(")]
        self.assertLess(get_resource.index("move.l %1,-(%%sp)"),
                        get_resource.index("move.w %2,-(%%sp)"))
        self.assertLess(get_resource.index("subq.l #4,%%sp"),
                        get_resource.index("move.l %1,-(%%sp)"))
        self.assertLess(get_resource.index(".short 0xA9A0"),
                        get_resource.index("move.l (%%sp)+,%0"))
        self.assertIn("uint16_t mac68k_arg_0 = (uint16_t)load;", header)
        self.assertIn('#error "Resources.h requires an M68k target"', header)
        self.assertIn("sizeof(ResType) == 4", header)
        self.assertIn("MAC68K_MODULE_ALIGNOF(ResFileRefNum) == 2", header)

    def test_abi_manifest_has_no_documentation_prose(self) -> None:
        manifest = json.loads(
            self.outputs[pathlib.Path("api/generated/Resources.abi.json")]
        )
        self.assertEqual(manifest["format"], "llvm-mac68k-module-abi")
        self.assertEqual(manifest["module_id"], "Resources")
        self.assertEqual(len(manifest["routines"]), 25)
        self.assertNotIn("summary", json.dumps(manifest))

    def test_rejects_missing_result_slot(self) -> None:
        routine = copy.deepcopy(self.by_name["GetResource"])
        del routine["bridge"]["result"]
        routines = list(self.loaded.routines)
        routines[routines.index(self.by_name["GetResource"])] = routine
        loaded = dataclasses.replace(self.loaded, routines=tuple(routines))
        with self.assertRaisesRegex(modulegen.ModuleError, "requires a stack result slot"):
            modulegen.validate_module(loaded)

    def test_rejects_wrong_parameter_width(self) -> None:
        routine = copy.deepcopy(self.by_name["GetResource"])
        routine["parameters"][0]["passing"]["width"] = "word"
        routines = list(self.loaded.routines)
        routines[routines.index(self.by_name["GetResource"])] = routine
        loaded = dataclasses.replace(self.loaded, routines=tuple(routines))
        with self.assertRaisesRegex(modulegen.ModuleError, "width disagrees"):
            modulegen.validate_module(loaded)


if __name__ == "__main__":
    unittest.main()
