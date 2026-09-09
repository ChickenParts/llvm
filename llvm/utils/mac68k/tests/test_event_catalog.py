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


class EventCatalogTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.loaded = modulegen.load_module(ROOT, "Events")
        cls.outputs = modulegen.render_outputs(cls.loaded)
        cls.by_name = {item["name"]: item for item in cls.loaded.routines}

    def test_checked_in_outputs_are_deterministic(self) -> None:
        modulegen.check_outputs(self.loaded, self.outputs)
        with tempfile.TemporaryDirectory() as directory:
            generated = dataclasses.replace(self.loaded, root=pathlib.Path(directory))
            modulegen.write_outputs(generated, self.outputs)
            for relative, expected in self.outputs.items():
                self.assertEqual((generated.root / relative).read_text(encoding="utf-8"), expected)

    def test_event_loop_surface_is_present(self) -> None:
        expected = {
            "GetNextEvent", "WaitNextEvent", "EventAvail", "GetMouse",
            "Button", "StillDown", "WaitMouseUp", "GetKeys",
            "KeyTranslate", "TickCount", "FlushEvents", "SystemTask",
            "SystemEvent",
        }
        self.assertEqual(set(self.by_name), expected)

    def test_known_traps_and_boolean_results(self) -> None:
        expected = {
            "GetNextEvent": "0xA970",
            "WaitNextEvent": "0xA860",
            "EventAvail": "0xA971",
            "GetMouse": "0xA972",
            "Button": "0xA974",
            "StillDown": "0xA973",
            "WaitMouseUp": "0xA977",
            "GetKeys": "0xA976",
            "KeyTranslate": "0xA9C3",
            "TickCount": "0xA975",
            "FlushEvents": "0x201F",
            "SystemTask": "0xA9B4",
            "SystemEvent": "0xA9B2",
        }
        self.assertEqual(
            {name: item["bridge"]["trap_words"][0]
             for name, item in self.by_name.items()},
            expected,
        )
        for name in ("GetNextEvent", "WaitNextEvent", "EventAvail",
                     "Button", "StillDown", "WaitMouseUp", "SystemEvent"):
            self.assertEqual(self.by_name[name]["bridge"]["result"],
                             {"kind": "stack", "width": "word"})

    def test_generated_record_callback_and_wait_stack_order(self) -> None:
        header = self.outputs[pathlib.Path("include/Events.h")]
        self.assertIn('#include "Quickdraw.h"', header)
        self.assertIn("typedef struct EventRecord {", header)
        self.assertIn("offsetof(EventRecord, where) == 10", header)
        self.assertIn("typedef void (MAC68K_PASCAL *FKEYProcPtr)(void);", header)
        wait = header[header.index("Boolean WaitNextEvent("):
                      header.index("Boolean EventAvail(")]
        self.assertLess(wait.index("suba.l #2,%%sp"), wait.index("move.w %1,-(%%sp)"))
        self.assertLess(wait.index("move.w %1,-(%%sp)"), wait.index("move.l %2,-(%%sp)"))
        self.assertLess(wait.index("move.l %2,-(%%sp)"), wait.index("move.l %3,-(%%sp)"))
        self.assertLess(wait.index("move.l %3,-(%%sp)"), wait.index("move.l %4,-(%%sp)"))
        self.assertLess(wait.index(".short 0xA860"), wait.index("move.w (%%sp)+,%0"))

    def test_manifest_records_quickdraw_dependency_without_prose(self) -> None:
        manifest = json.loads(
            self.outputs[pathlib.Path("api/generated/Events.abi.json")]
        )
        self.assertEqual(manifest["dependencies"], ["Quickdraw"])
        self.assertEqual(manifest["module_id"], "Events")
        self.assertEqual(len(manifest["routines"]), 13)
        self.assertNotIn("summary", json.dumps(manifest))

    def test_rejects_wrong_boolean_result_width(self) -> None:
        routine = copy.deepcopy(self.by_name["WaitNextEvent"])
        routine["bridge"]["result"]["width"] = "long"
        routines = list(self.loaded.routines)
        routines[routines.index(self.by_name["WaitNextEvent"])] = routine
        loaded = dataclasses.replace(self.loaded, routines=tuple(routines))
        with self.assertRaisesRegex(modulegen.ModuleError, "result width disagrees"):
            modulegen.validate_module(loaded)


if __name__ == "__main__":
    unittest.main()
