# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import json
import pathlib
import re
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from typing import Any

INDEX_FORMAT = "llvm-mac68k-api-catalog-extension"
MODULE_FORMAT = "llvm-mac68k-api-module"
ROUTINES_FORMAT = "llvm-mac68k-api-module-routines"
GENERATOR = "llvm-mac68k-modulegen-v1"
ABI_FORMAT = "llvm-mac68k-module-abi"
SCHEMA_VERSION = 1
C_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
TRAP = re.compile(r"^0x[0-9A-Fa-f]{4}$")
TYPE_CATEGORIES = ("aliases", "pointer_types", "array_types", "records", "callbacks")


class ModuleError(ValueError):
    pass


def require(ok: bool, message: str) -> None:
    if not ok:
        raise ModuleError(message)


def read_json(path: pathlib.Path) -> dict[str, Any]:
    try:
        value = json.loads(path.read_text(encoding="utf-8"))
    except OSError as error:
        raise ModuleError(f"cannot read {path}: {error}") from error
    except json.JSONDecodeError as error:
        raise ModuleError(f"{path}:{error.lineno}:{error.colno}: {error.msg}") from error
    require(isinstance(value, dict), f"{path}: expected a JSON object")
    return value


def identifier(value: object, path: str) -> str:
    require(isinstance(value, str) and C_NAME.fullmatch(value) is not None,
            f"{path}: expected a C identifier")
    return value


def positive(value: object, path: str, *, zero_ok: bool = False) -> int:
    minimum = 0 if zero_ok else 1
    require(isinstance(value, int) and not isinstance(value, bool) and value >= minimum,
            f"{path}: expected an integer >= {minimum}")
    return value


@dataclass(frozen=True)
class Layout:
    size: int
    alignment: int
    pointer_like: bool = False


@dataclass(frozen=True)
class LoadedModule:
    root: pathlib.Path
    index_path: pathlib.Path
    index: Mapping[str, Any]
    module: Mapping[str, Any]
    routines: tuple[Mapping[str, Any], ...]
    references: Mapping[str, Mapping[str, Any]]
    fragment_paths: tuple[pathlib.Path, ...]
    layouts: Mapping[str, Layout]

    @property
    def module_id(self) -> str:
        return str(self.module["id"])

    @property
    def outputs(self) -> Mapping[str, str]:
        outputs = self.index.get("outputs")
        require(isinstance(outputs, dict), f"{self.index_path}: missing outputs")
        return outputs


def add_layouts(layouts: dict[str, Layout], owner: Mapping[str, Any]) -> None:
    for item in owner.get("integer_types", ()):
        layouts[item["name"]] = Layout(item["size"], item["alignment"])
    for item in owner.get("pointer_types", ()):
        layouts[item["name"]] = Layout(item["size"], item["alignment"], True)
    for item in owner.get("array_types", ()):
        layouts[item["name"]] = Layout(item["size"], item["alignment"], True)
    for item in owner.get("records", ()):
        layouts[item["name"]] = Layout(item["size"], item["alignment"])
    for item in owner.get("callbacks", ()):
        layouts[item["name"]] = Layout(item["size"], item["alignment"], True)


def resolve_aliases(layouts: dict[str, Layout], aliases: Sequence[Mapping[str, Any]]) -> None:
    pending = list(aliases)
    while pending:
        rest = []
        for item in pending:
            target = layouts.get(item.get("target"))
            if target is None:
                rest.append(item)
                continue
            require((item.get("size"), item.get("alignment")) ==
                    (target.size, target.alignment),
                    f"{item.get('name')}: layout disagrees with {item.get('target')}")
            layouts[item["name"]] = Layout(item["size"], item["alignment"],
                                            target.pointer_like)
        require(len(rest) < len(pending),
                "unresolved aliases: " + ", ".join(str(x.get("name")) for x in rest))
        pending = rest


def core_layouts(root: pathlib.Path) -> dict[str, Layout]:
    catalog = read_json(root / "api" / "catalog.json")
    owners = catalog.get("modules")
    require(isinstance(owners, list), "api/catalog.json: modules must be an array")
    layouts = {"void": Layout(0, 1), "char": Layout(1, 1)}
    aliases: list[Mapping[str, Any]] = []
    for owner in owners:
        require(isinstance(owner, dict), "api/catalog.json: invalid module")
        add_layouts(layouts, owner)
        aliases.extend(owner.get("aliases", ()))
    resolve_aliases(layouts, aliases)
    return layouts


def merge_layouts(destination: dict[str, Layout], source: Mapping[str, Layout],
                  owner: str) -> None:
    for name, layout in source.items():
        existing = destination.get(name)
        require(existing is None or existing == layout,
                f"{owner}: conflicting layout for {name}")
        destination[name] = layout


def load_module(root: pathlib.Path, module_id: str,
                _stack: tuple[str, ...] = ()) -> LoadedModule:
    require(module_id not in _stack,
            "module dependency cycle: " + " -> ".join((*_stack, module_id)))
    catalog_dir = root / "api" / "catalog.d"
    index_path = catalog_dir / f"{module_id}.index.json"
    index = read_json(index_path)
    require(index.get("format") == INDEX_FORMAT, f"{index_path}: invalid format")
    require(index.get("schema_version") == SCHEMA_VERSION, f"{index_path}: bad schema")
    require(index.get("module_id") == module_id, f"{index_path}: module mismatch")
    require(index.get("generator") == GENERATOR, f"{index_path}: bad generator")
    dependencies = index.get("dependencies", [])
    require(isinstance(dependencies, list) and
            all(isinstance(item, str) and C_NAME.fullmatch(item) for item in dependencies),
            f"{index_path}: dependencies must be module identifiers")
    require(len(set(dependencies)) == len(dependencies),
            f"{index_path}: duplicate dependency")
    require(module_id not in dependencies, f"{index_path}: module depends on itself")
    names = index.get("fragments")
    require(isinstance(names, list) and names, f"{index_path}: fragments must be nonempty")
    paths = tuple(catalog_dir / str(name) for name in names)
    fragments = tuple(read_json(path) for path in paths)
    module_fragments = [x for x in fragments if x.get("format") == MODULE_FORMAT]
    require(len(module_fragments) == 1, f"{index_path}: expected one module fragment")
    module = module_fragments[0].get("module")
    require(isinstance(module, dict) and module.get("id") == module_id,
            f"{index_path}: invalid module fragment")
    routines: list[Mapping[str, Any]] = []
    for path, fragment in zip(paths, fragments):
        if fragment.get("format") == MODULE_FORMAT:
            continue
        require(fragment.get("format") == ROUTINES_FORMAT, f"{path}: invalid format")
        require(fragment.get("module_id") == module_id, f"{path}: module mismatch")
        require(fragment.get("schema_version") == SCHEMA_VERSION, f"{path}: bad schema")
        items = fragment.get("routines")
        require(isinstance(items, list), f"{path}: routines must be an array")
        routines.extend(items)
    references = index.get("references")
    require(isinstance(references, dict) and references,
            f"{index_path}: references must be nonempty")
    layouts = core_layouts(root)
    dependency_headers: list[str] = []
    for dependency in dependencies:
        loaded_dependency = load_module(root, dependency, (*_stack, module_id))
        merge_layouts(layouts, loaded_dependency.layouts,
                      f"dependency {dependency!r}")
        dependency_headers.append(str(loaded_dependency.module["header"]))
    includes = module.get("includes", [])
    for header in dependency_headers:
        require(header in includes,
                f"{module_id}: dependency header {header!r} is not included")
    add_layouts(layouts, module)
    resolve_aliases(layouts, module.get("aliases", ()))
    loaded = LoadedModule(root, index_path, index, module, tuple(routines),
                          references, paths, layouts)
    validate_module(loaded)
    return loaded


def validate_refs(loaded: LoadedModule, values: object, path: str) -> None:
    require(isinstance(values, list), f"{path}: expected an array")
    for value in values:
        require(value in loaded.references, f"{path}: unknown reference {value!r}")


def validate_module(loaded: LoadedModule) -> None:
    module = loaded.module
    identifier(module.get("id"), "module.id")
    for key in ("header", "guard", "title", "summary"):
        require(isinstance(module.get(key), str) and module[key], f"module.{key}: required")
    validate_refs(loaded, module.get("references", []), "module.references")
    includes = module.get("includes", [])
    require(isinstance(includes, list) and all(isinstance(x, str) and x for x in includes),
            "module.includes: expected a string array")
    require(set(loaded.outputs) == {"header", "documentation", "abi_manifest"},
            f"{loaded.index_path}: unexpected output set")

    type_names: set[str] = set()
    opaque_names: set[str] = set()
    for item in module.get("opaque_records", []):
        name = identifier(item.get("name"), "module.opaque_records.name")
        require(name not in type_names and name not in opaque_names, f"duplicate type {name}")
        opaque_names.add(name)
        require(isinstance(item.get("summary"), str) and item["summary"],
                f"{name}: missing summary")
    for category in TYPE_CATEGORIES:
        items = module.get(category, [])
        require(isinstance(items, list), f"module.{category}: expected an array")
        for item in items:
            name = identifier(item.get("name"), f"module.{category}.name")
            require(name not in type_names and name not in opaque_names, f"duplicate type {name}")
            type_names.add(name)
            require(name in loaded.layouts, f"{name}: missing layout")
            require(isinstance(item.get("summary"), str) and item["summary"],
                    f"{name}: missing summary")

    for item in module.get("aliases", []):
        require(item.get("target") in loaded.layouts,
                f"{item['name']}: unknown alias target {item.get('target')!r}")
    pointer_layout = loaded.layouts.get("Ptr")
    for item in module.get("pointer_types", []):
        require(item.get("pointee") in loaded.layouts or item.get("pointee") in opaque_names,
                f"{item['name']}: unknown pointee {item.get('pointee')!r}")
        require(isinstance(item.get("const_pointee"), bool),
                f"{item['name']}: const_pointee must be Boolean")
        if pointer_layout is not None:
            require((item["size"], item["alignment"]) ==
                    (pointer_layout.size, pointer_layout.alignment),
                    f"{item['name']}: pointer layout disagrees with target ABI")
    for item in module.get("array_types", []):
        element = loaded.layouts.get(item.get("element"))
        require(element is not None, f"{item['name']}: unknown array element")
        count = positive(item.get("count"), f"{item['name']}.count")
        require(item["size"] == element.size * count, f"{item['name']}: array size is wrong")
        require(item["alignment"] == element.alignment,
                f"{item['name']}: array alignment is wrong")
    for record in module.get("records", []):
        fields = record.get("fields")
        require(isinstance(fields, list) and fields, f"{record['name']}: fields required")
        seen: set[str] = set()
        ranges: list[tuple[int, int, str]] = []
        for field in fields:
            name = identifier(field.get("name"), f"{record['name']}.field")
            require(name not in seen, f"{record['name']}: duplicate field {name}")
            seen.add(name)
            layout = loaded.layouts.get(field.get("type"))
            require(layout is not None, f"{record['name']}.{name}: unknown type")
            offset = positive(field.get("offset"), f"{record['name']}.{name}.offset", zero_ok=True)
            require(offset % layout.alignment == 0,
                    f"{record['name']}.{name}: field is misaligned")
            require(offset + layout.size <= record["size"],
                    f"{record['name']}.{name}: field extends beyond record")
            for start, end, other in ranges:
                require(offset >= end or offset + layout.size <= start,
                        f"{record['name']}.{name}: overlaps {other}")
            ranges.append((offset, offset + layout.size, name))
    for callback in module.get("callbacks", []):
        require(callback.get("calling_convention") in {"c", "pascal"},
                f"{callback['name']}: invalid calling convention")
        require(callback.get("return_type") in loaded.layouts,
                f"{callback['name']}: unknown return type")
        parameters = callback.get("parameters")
        require(isinstance(parameters, list), f"{callback['name']}: parameters must be an array")
        seen: set[str] = set()
        for parameter in parameters:
            name = identifier(parameter.get("name"), f"{callback['name']}.parameter")
            require(name not in seen, f"{callback['name']}: duplicate parameter {name}")
            seen.add(name)
            require(parameter.get("type") in loaded.layouts,
                    f"{callback['name']}.{name}: unknown type")
        if pointer_layout is not None:
            require((callback["size"], callback["alignment"]) ==
                    (pointer_layout.size, pointer_layout.alignment),
                    f"{callback['name']}: callback pointer layout is wrong")

    constant_names: set[str] = set()
    for constant in module.get("constants", []):
        name = identifier(constant.get("name"), "constant.name")
        require(name not in constant_names, f"duplicate constant {name}")
        constant_names.add(name)
        require(constant.get("type") in loaded.layouts, f"{name}: unknown type")
        require(isinstance(constant.get("value"), int) and
                not isinstance(constant.get("value"), bool),
                f"{name}: value must be integer")
        require(isinstance(constant.get("summary"), str) and constant["summary"],
                f"{name}: missing summary")

    routine_names: set[str] = set()
    for routine in loaded.routines:
        validate_routine(loaded, routine, routine_names)


def validate_routine(loaded: LoadedModule, routine: Mapping[str, Any],
                     routine_names: set[str]) -> None:
    name = identifier(routine.get("name"), "routine.name")
    require(name not in routine_names, f"duplicate routine {name}")
    routine_names.add(name)
    identifier(routine.get("system_name"), f"{name}.system_name")
    require(routine.get("return_type") in loaded.layouts, f"{name}: unknown return type")
    require(isinstance(routine.get("summary"), str) and routine["summary"],
            f"{name}: missing summary")
    require(isinstance(routine.get("manager"), str) and routine["manager"],
            f"{name}: missing manager")
    availability = routine.get("availability")
    require(isinstance(availability, dict) and
            isinstance(availability.get("minimum_system"), str) and
            availability["minimum_system"], f"{name}: invalid availability")
    validate_refs(loaded, routine.get("references", []), f"{name}.references")
    bridge = routine.get("bridge")
    require(isinstance(bridge, dict) and bridge.get("kind") == "stack-trap",
            f"{name}: only stack-trap bridges are supported")
    require(bridge.get("callee_pops_arguments") is True,
            f"{name}: Toolbox bridge must pop arguments")
    words = bridge.get("trap_words")
    require(isinstance(words, list) and words and
            all(isinstance(word, str) and TRAP.fullmatch(word) for word in words),
            f"{name}: invalid trap words")
    clobbers = bridge.get("clobbers")
    require(isinstance(clobbers, list) and "memory" in clobbers and "cc" in clobbers,
            f"{name}: incomplete clobber set")
    return_layout = loaded.layouts[routine["return_type"]]
    result = bridge.get("result")
    if return_layout.size == 0:
        require(result is None, f"{name}: void routine has a result slot")
    else:
        require(isinstance(result, dict) and result.get("kind") == "stack",
                f"{name}: non-void routine requires a stack result slot")
        width = result.get("width")
        require(width in {"word", "long"}, f"{name}: invalid result width")
        expected = 2 if width == "word" else 4
        require(return_layout.size == expected or
                (return_layout.size == 1 and expected == 2),
                f"{name}: result width disagrees with return type")
    parameters = routine.get("parameters")
    require(isinstance(parameters, list), f"{name}: parameters must be an array")
    parameter_names: set[str] = set()
    for parameter in parameters:
        parameter_name = identifier(parameter.get("name"), f"{name}.parameter")
        require(parameter_name not in parameter_names,
                f"{name}: duplicate parameter {parameter_name}")
        parameter_names.add(parameter_name)
        layout = loaded.layouts.get(parameter.get("type"))
        require(layout is not None, f"{name}.{parameter_name}: unknown type")
        passing = parameter.get("passing")
        require(isinstance(passing, dict) and passing.get("kind") == "stack",
                f"{name}.{parameter_name}: expected stack passing")
        width = passing.get("width")
        require(width in {"word", "long"}, f"{name}.{parameter_name}: invalid width")
        expected = 2 if width == "word" else 4
        require(layout.size == expected or (layout.size == 1 and expected == 2),
                f"{name}.{parameter_name}: width disagrees with type")
        constraint = passing.get("constraint")
        require(constraint in {"d", "a"}, f"{name}.{parameter_name}: bad constraint")
        require(not layout.pointer_like or constraint == "a",
                f"{name}.{parameter_name}: pointer requires address register")
