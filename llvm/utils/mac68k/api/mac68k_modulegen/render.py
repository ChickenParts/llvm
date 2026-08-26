# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

from __future__ import annotations

import difflib
import hashlib
import json
import pathlib
from collections.abc import Mapping, Sequence
from typing import Any

from .model import ABI_FORMAT, LoadedModule, read_json, require


def reference_label(reference: Mapping[str, Any]) -> str:
    parts = [str(reference["title"])]
    for key in ("edition", "locator"):
        if reference.get(key):
            parts.append(str(reference[key]))
    return ", ".join(parts)


def comments(loaded: LoadedModule, summary: str, references: Sequence[str]) -> list[str]:
    lines = ["/**", f" * {summary}"]
    if references:
        lines.append(" *")
        for key in references:
            reference = loaded.references[key]
            lines.append(f" * @see {reference_label(reference)} ({reference['publisher']}).")
    return [*lines, " */"]


def literal(item: Mapping[str, Any]) -> str:
    value = int(item["value"])
    if item.get("radix") == 16:
        text = f"0x{value:0{int(item.get('hex_width', 1))}X}"
    else:
        text = str(value)
    return text + str(item.get("suffix", ""))


def signature(routine: Mapping[str, Any]) -> str:
    parameters = ", ".join(f"{x['type']} {x['name']}" for x in routine["parameters"])
    return f"{routine['return_type']} {routine['name']}({parameters or 'void'})"


def abi_description(routine: Mapping[str, Any]) -> str:
    bridge = routine["bridge"]
    parts = []
    result = bridge.get("result")
    if result:
        parts.append(f"{result['width']} result slot")
    parts.extend(f"{x['name']}:{x['type']} {x['passing']['width']}"
                 for x in routine["parameters"])
    return "Pascal stack (" + ", ".join(parts or ["no values"]) + \
        "), callee pop; trap " + " ".join(bridge["trap_words"])


def routine_comment(loaded: LoadedModule, routine: Mapping[str, Any]) -> list[str]:
    del loaded
    return ["/**", f" * {routine['summary']}", " *",
            f" * ABI: {abi_description(routine)}", " */"]


def render_routine(loaded: LoadedModule, routine: Mapping[str, Any]) -> list[str]:
    bridge = routine["bridge"]
    result = bridge.get("result")
    lines = routine_comment(loaded, routine)
    lines += ["static __inline__ __attribute__((__always_inline__))", f"{signature(routine)} {{"]
    output = reserve = collect = ""
    if result:
        layout = loaded.layouts[routine["return_type"]]
        if result["width"] == "word":
            lines.append('  register uint32_t mac68k_result __asm__("d3");')
            output, reserve, collect = ('"=&d"(mac68k_result)',
                                        "subq.l #2,%%sp", "move.w (%%sp)+,%0")
        elif layout.pointer_like:
            lines.append('  register uintptr_t mac68k_result __asm__("a2");')
            output, reserve, collect = ('"=&a"(mac68k_result)',
                                        "subq.l #4,%%sp", "move.l (%%sp)+,%0")
        else:
            lines.append('  register uint32_t mac68k_result __asm__("d3");')
            output, reserve, collect = ('"=&d"(mac68k_result)',
                                        "subq.l #4,%%sp", "move.l (%%sp)+,%0")
    operands: list[str] = []
    for index, parameter in enumerate(routine["parameters"]):
        layout = loaded.layouts[parameter["type"]]
        if parameter["passing"]["width"] == "word" and layout.size == 1:
            local = f"mac68k_arg_{index}"
            lines.append(f"  uint16_t {local} = (uint16_t){parameter['name']};")
            operands.append(local)
        else:
            operands.append(parameter["name"])
    fragments = ([reserve] if reserve else [])
    fragments += [
        f"move.{('w' if x['passing']['width'] == 'word' else 'l')} "
        f"%{index + (1 if result else 0)},-(%%sp)"
        for index, x in enumerate(routine["parameters"])
    ]
    fragments += [f".word {word}" for word in bridge["trap_words"]]
    if collect:
        fragments.append(collect)
    lines.append("  __asm__ volatile(")
    for index, fragment in enumerate(fragments):
        lines.append(f'      "{fragment}' +
                     ("\\n\\t\"" if index + 1 != len(fragments) else '"'))
    lines.append(f"      : {output}" if result else "      :")
    inputs = ", ".join(
        f'"{x["passing"]["constraint"]}"({operands[index]})'
        for index, x in enumerate(routine["parameters"])
    )
    lines.append(f"      : {inputs}" if inputs else "      :")
    lines.append("      : " + ", ".join(f'"{x}"' for x in bridge["clobbers"]) + ");")
    if result:
        return_type = routine["return_type"]
        if loaded.layouts[return_type].pointer_like:
            lines.append(f"  return ({return_type})(uintptr_t)mac68k_result;")
        else:
            lines.append(f"  return ({return_type})mac68k_result;")
    return [*lines, "}", ""]


def render_header(loaded: LoadedModule) -> str:
    module = loaded.module
    filename, title = module["header"], module["title"]
    lines = [
        f"//===-- {filename} - {title} " + "-" * max(1, 64 - len(filename) - len(title)) + "===//",
        "//", "// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.",
        "// See https://llvm.org/LICENSE.txt for license information.",
        "// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception", "//",
        "//===----------------------------------------------------------------------===//", "//",
        f"// Generated by api/modulegen.py from api/catalog.d/{loaded.module_id}.*.json.",
        "// Do not edit this file directly.", "//",
        "// Only normalized interoperability facts and concise original summaries",
        "// are retained; historical comments and source representation are absent.", "//",
        "//===----------------------------------------------------------------------===//", "",
        f"#ifndef {module['guard']}", f"#define {module['guard']}", "",
        "#if !defined(__m68k__)", f'#error "{filename} requires an M68k target"', "#endif", "",
    ]
    lines += [f'#include "{name}"' for name in module.get("includes", ())]
    if module.get("includes"):
        lines.append("")
    lines += ["/**", " * Interface references:"]
    for key in module["references"]:
        reference = loaded.references[key]
        lines.append(f" * - {reference_label(reference)} ({reference['publisher']}).")
    lines += [" */", ""]
    aliases = module.get("aliases", ())
    for item in aliases:
        lines += comments(loaded, item["summary"], module["references"])
        lines += [f"typedef {item['target']} {item['name']};", ""]
    if aliases:
        lines += ["#if defined(__cplusplus)", "#define MAC68K_MODULE_STATIC_ASSERT static_assert",
                  "#define MAC68K_MODULE_ALIGNOF(type) alignof(type)", "#else",
                  "#define MAC68K_MODULE_STATIC_ASSERT _Static_assert",
                  "#define MAC68K_MODULE_ALIGNOF(type) _Alignof(type)", "#endif", ""]
        for item in aliases:
            lines += [
                f'MAC68K_MODULE_STATIC_ASSERT(sizeof({item["name"]}) == {item["size"]}, '
                f'"{item["name"]} size");',
                f'MAC68K_MODULE_STATIC_ASSERT(MAC68K_MODULE_ALIGNOF({item["name"]}) == '
                f'{item["alignment"]}, "{item["name"]} alignment");',
            ]
        lines += ["", "#undef MAC68K_MODULE_ALIGNOF", "#undef MAC68K_MODULE_STATIC_ASSERT", ""]
    constants = module.get("constants", ())
    if constants:
        lines += [f"/* Machine-generated {title} constants. */", "enum {"]
        for index, item in enumerate(constants):
            lines.append(f"  {item['name']} = {literal(item)}" +
                         ("," if index + 1 != len(constants) else ""))
        lines += ["};", ""]
    for routine in loaded.routines:
        lines += render_routine(loaded, routine)
    return "\n".join([*lines, f"#endif // {module['guard']}", ""])


def render_docs(loaded: LoadedModule) -> str:
    module = loaded.module
    lines = [f"# {module['title']} API/ABI reference", "",
             f"> Generated from `api/catalog.d/{loaded.module_id}.*.json` by `api/modulegen.py`.",
             "", module["summary"], "", "## Types", "",
             "| Name | ABI form | Size | Alignment | Meaning |",
             "|---|---|---:|---:|---|"]
    for item in module.get("aliases", ()):
        lines.append(f"| `{item['name']}` | alias of `{item['target']}` | {item['size']} | "
                     f"{item['alignment']} | {item['summary']} |")
    lines += ["", "## Constants", "", "| Name | Value | Meaning |", "|---|---:|---|"]
    for item in module.get("constants", ()):
        lines.append(f"| `{item['name']}` | `{literal(item)}` | {item['summary']} |")
    lines += ["", "## Routines", "",
              "| Routine | Trap | Stack ABI | Availability | Summary |",
              "|---|---|---|---|---|"]
    for routine in loaded.routines:
        lines.append(f"| `{signature(routine)}` | `{' '.join(routine['bridge']['trap_words'])}` | "
                     f"{abi_description(routine)} | {routine['availability']['minimum_system']} | "
                     f"{routine['summary']} |")
    lines += ["", "## References", ""]
    for key, reference in loaded.references.items():
        lines += [f"### `{key}` — {reference_label(reference)}", "",
                  f"Publisher: {reference['publisher']}.", "", str(reference["note"]), ""]
    return "\n".join(lines).rstrip() + "\n"


def render_abi(loaded: LoadedModule) -> str:
    fragments = []
    for path in loaded.fragment_paths:
        canonical = json.dumps(read_json(path), sort_keys=True,
                               separators=(",", ":")).encode()
        fragments.append({"path": path.name,
                          "sha256": hashlib.sha256(canonical).hexdigest()})
    strip = lambda item, removed: {k: v for k, v in item.items() if k not in removed}
    value = {
        "format": ABI_FORMAT, "schema_version": 1, "module_id": loaded.module_id,
        "header": loaded.module["header"], "fragments": fragments,
        "types": [strip(x, {"summary", "references"}) for x in loaded.module.get("aliases", ())],
        "constants": [strip(x, {"summary", "references"}) for x in loaded.module.get("constants", ())],
        "routines": [strip(x, {"summary", "references", "manager"}) for x in loaded.routines],
    }
    return json.dumps(value, sort_keys=True, separators=(",", ":")) + "\n"


def render_outputs(loaded: LoadedModule) -> dict[pathlib.Path, str]:
    return {pathlib.Path(loaded.outputs["header"]): render_header(loaded),
            pathlib.Path(loaded.outputs["documentation"]): render_docs(loaded),
            pathlib.Path(loaded.outputs["abi_manifest"]): render_abi(loaded)}


def write_outputs(loaded: LoadedModule, outputs: Mapping[pathlib.Path, str]) -> None:
    for relative, text in outputs.items():
        path = loaded.root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8", newline="\n")


def check_outputs(loaded: LoadedModule, outputs: Mapping[pathlib.Path, str]) -> None:
    stale = []
    for relative, expected in outputs.items():
        path = loaded.root / relative
        actual = path.read_text(encoding="utf-8") if path.exists() else ""
        if actual != expected:
            stale.append(relative)
            print("\n".join(difflib.unified_diff(actual.splitlines(), expected.splitlines(),
                  fromfile=str(relative), tofile=f"{relative} (generated)", lineterm="")),
                  file=sys.stderr)
    require(not stale, "stale generated outputs: " + ", ".join(map(str, stale)))
